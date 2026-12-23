// Exercise current and legacy invoice data and a signed webhook against
// the real attribution and sale code, with no live services.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const ts = require("typescript");
const modules = new Map();
function load(name) {
  if (!name.startsWith("@/")) return require(name);
  if (modules.has(name)) return modules.get(name);
  const mod = { exports: {} };
  modules.set(name, mod.exports);
  const file = new URL("../" + name.slice(2) + ".ts", import.meta.url);
  const js = ts.transpileModule(readFileSync(file, "utf8"), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true },
  }).outputText;
  new Function("require", "module", "exports", js)(load, mod, mod.exports);
  return mod.exports;
}
const { partnerInvoice } = load("@/lib/partnerInvoices");
const { PARTNER_BPS } = load("@/lib/partners");
const { partnerTotals, reverseCommission } = load("@/lib/partnerSales");
const kv = "https://kv.invoice.test.invalid", link = "plink_Abc", who = "creator@example.test";
const code = "a".repeat(24), reference = "sp_" + "b".repeat(32), visitor = "c".repeat(32);
const now = Math.floor(Date.now() / 1000);
const sub = "sub_123", customer = "cus_123", price = "price_123";
const K = new Map();
let sessions, payments, calls, down;
Object.assign(process.env, {
  VERCEL_ENV: "preview", STRIPE_SECRET_KEY: "sk_test_unused", SONA_PARTNERS: "1",
  SONA_PARTNER_SECRET: "test-only",
  SONA_PARENT_SUB_LINK_URL: "https://buy.stripe.com/test_sample",
  SONA_PARENT_SUB_CENTS: "1200", KV_REST_API_URL: kv, KV_REST_API_TOKEN: "unused",
});
delete process.env.STRIPE_PRO_PRODUCT_IDS;
globalThis.fetch = async (url, init = {}) => {
  if (String(url) === kv) {
    const cmd = JSON.parse(init.body);
    const [op, key, value, ...args] = cmd;
    if (down === "kv") return new Response("{}", {status:503});
    let result;
    if (op === "GET") result = K.get(key) ?? null;
    else if (op === "SET") {
      if (args.includes("NX") && K.has(key)) result = null;
      else { K.set(key, value); result = "OK"; }
    } else if (op === "EXPIRE") result = K.has(key) ? 1 : 0;
    else if (op === "LRANGE") result = [];
    else if (op === "MGET") result = cmd.slice(1).map(k=>K.get(k) ?? null);
    else if (op === "ZREVRANGE") result = [...K.keys()].filter(k=>k.startsWith(key+":")).map(k=>k.slice(key.length+1));
    else if (op === "EVAL" && key.startsWith("-- partner:refund")) {
      K.set(args[0],String(Math.max(Number(K.get(args[0])||0), Number(args[1])))); result = 1;
    }
    else if (op === "ZADD") { K.set(key + ":" + args[0], value); result = 1; }
    else throw new Error("unknown store operation " + op);
    return Response.json({result});
  }
  const u = new URL(url);
  assert.equal(u.origin, "https://api.stripe.com");
  assert.equal(init.method, "GET");
  calls.push(u.pathname);
  if (down === u.pathname) return Response.json({error:{message:"offline"}},{status:503});
  if (u.pathname === "/v1/checkout/sessions") {
    assert.equal(u.searchParams.get("subscription"), sub);
    assert.ok([...u.searchParams.values()].includes("data.line_items"));
    return Response.json({object:"list",data:sessions,has_more:false});
  }
  assert.equal(u.pathname, "/v1/invoice_payments");
  assert.equal(u.searchParams.get("invoice"), "in_123");
  assert.equal(u.searchParams.get("status"), "paid");
  return Response.json({object:"list",data:payments,has_more:false});
};

function setup(plan = "month") {
  calls = []; down = "";
  process.env.SONA_PARENT_SUB_LINK_ID = link;
  process.env.SONA_PARENT_SUB_INTERVAL = plan;
  K.clear();
  K.set("partner:owner:" + code, who);
  K.set("slpacct:" + who, JSON.stringify({clinicianRole:"slpa",partnerCode:code,partnerAcceptedAt:1}));
  K.set("partner:ticket:" + reference, JSON.stringify({visitor, code, live:false, bps:PARTNER_BPS, plan, created:(now - 60) * 1000}));
  sessions = [{id:"cs_123", status:"complete", mode:"subscription", livemode:false, currency:"usd", payment_status:"paid",
    subscription:sub, payment_link:link, customer, client_reference_id:reference, created:now - 30,
    line_items:{has_more:false, data:[{quantity:1,price:{id:price,currency:"usd",unit_amount:1200,product:"prod_123",
      recurring:{interval:plan,interval_count:1}}}]}}];
  payments = [{status:"paid",invoice:"in_123",amount_paid:999,livemode:false,currency:"usd",payment:{type:"payment_intent",payment_intent:"pi_first"}}];
  return {
    id:"in_123", object:"invoice", status:"paid", livemode:false, currency:"usd", billing_reason:"subscription_create",
    amount_paid:999, total:999, total_excluding_tax:900, customer, customer_email:" Buyer@Example.test ", created:now,
    parent:{type:"subscription_details",subscription_details:{subscription:sub,metadata:{}}},
    lines:{has_more:false, data:[{currency:"usd",quantity:1,pricing:{price_details:{price}},
      parent:{type:"subscription_item_details",subscription_item_details:{subscription:sub,proration:false}}}]},
  };
}

const sales = () => [...K.keys()].filter(k => k.startsWith("partner:sale:")).map(k => JSON.parse(K.get(k)));
for (const plan of ["month", "year"]) {
  const first = setup(plan);
  sessions[0].payment_status = "no_payment_required"; // trial ended before first charge
  await partnerInvoice(first, false);
  assert.equal(sales().length, 1);
  assert.equal(sales()[0].gross, 900); // after discount, excluding tax
  assert.equal(sales()[0].plan, plan);
  assert.equal(sales()[0].ref, "pi_first");
  assert.equal(sales()[0].bps, PARTNER_BPS);
  assert.equal(JSON.parse(K.get("partner:claim:" + reference)).binding, sub);
  K.delete("partner:ticket:" + reference);
  calls.length = 0;
  const renewal = { ...first, billing_reason:"subscription_cycle", created:now + 365 * 86400,
    payments:{data:[{...payments[0], payment:{type:"payment_intent",payment_intent:{id:"pi_next"}}}],has_more:false} };
  await partnerInvoice(renewal, false);
  await partnerInvoice(renewal, false);
  assert.deepEqual(sales().map(s => s.ref), ["pi_first","pi_next"]);
  assert.deepEqual(calls, []); // no lookup or checkout event needed, even after the ticket expires
  assert.ok(!JSON.stringify([...K.entries()]).toLowerCase().includes("buyer@example.test"));
  assert.equal((await partnerTotals(code)).pendingCents,720);
  await reverseCommission("pi_next",333,false); // $3.00 plus 33 cents of tax
  await reverseCommission("pi_next",333,false);
  await reverseCommission("pi_next",90,false);
  assert.equal((await partnerTotals(code)).pendingCents,600, "taxed renewal retains commission only on unrefunded pre-tax revenue");
  await reverseCommission("pi_next",Number.MAX_SAFE_INTEGER,false);
  await reverseCommission("pi_next",666,false);
  assert.equal((await partnerTotals(code)).pendingCents,360, "a dispute remains blocked");
  const delayed = setup(plan);
  await reverseCommission("pi_first",333,false);
  await partnerInvoice(delayed,false);
  await partnerInvoice(delayed,false);
  assert.equal((await partnerTotals(code)).pendingCents,240, "refund before the first taxable invoice is prorated once");
  await reverseCommission("pi_first",999,false);
  assert.equal((await partnerTotals(code)).pendingCents,0);
  console.log("PASS " + plan + " first charge, cached renewal, replay, discount, tax, refund order and buyer privacy");
}
{
  const old = setup();
  delete old.parent; delete old.total_excluding_tax;
  old.subscription = {id:sub}; old.tax = 50; old.payment_intent = "pi_old";
  old.lines.data = [{type:"subscription",quantity:1,currency:"usd",proration:false,subscription:sub,price:{id:price}}];
  await partnerInvoice(old, false);
  assert.equal(sales()[0].ref, "pi_old");
  assert.equal(sales()[0].gross, 949);
  assert.deepEqual(calls, ["/v1/checkout/sessions"]);
  console.log("PASS legacy invoice and line item schema");
}
for (const changes of [
  {amount_paid:0}, {status:"open"}, {paid_out_of_band:true}, {amount_paid_off_stripe:1},
  {billing_reason:"manual"}, {billing_reason:"subscription_update"}, {currency:"eur"}, {livemode:true},
  {id:""}, {collection_method:"send_invoice"},
  {total_excluding_tax:0}, {total_excluding_tax:960.5}, {customer_email:who}, {metadata:{plan:"slp-pro"}},
  {subscription_details:{metadata:{plan:"slp-caseload"}}}, {customer_email:""}, {customer:"cus_foreign"},
]) {
  const inv = setup();
  await partnerInvoice({...inv,...changes}, false);
  assert.deepEqual(sales(), [], JSON.stringify(changes));
}
for (const mutate of [
  i => i.parent.subscription_details.metadata = {plan:"slp-clinic"},
  i => i.lines.data[0].metadata = {plan:"slp-self"},
  i => i.lines.data[0].parent.subscription_item_details.proration = true,
  i => i.lines.data[0].pricing.price_details.price = "price_other",
  i => i.lines.data.push(i.lines.data[0]),
  () => sessions[0].payment_link = "plink_other",
  () => sessions[0].client_reference_id = "creator@example.test",
  () => { sessions[0].metadata = {reference}; delete sessions[0].client_reference_id; },
  () => sessions[0].subscription = "sub_other",
  () => sessions[0].mode = "payment",
  () => { sessions[0].status = "expired"; sessions[0].payment_status = "unpaid"; },
  () => sessions[0].livemode = true,
  () => sessions[0].metadata = {plan:"slp-pro"},
  () => sessions[0].line_items.data[0].price.recurring.interval = "year",
  () => sessions[0].line_items.data[0].price.unit_amount = 2300,
  () => payments[0].payment.type = "payment_record",
  () => payments[0].invoice = "in_mismatch",
  () => payments[0].amount_paid = 15,
  () => payments.push({...payments[0], payment:{type:"payment_intent",payment_intent:"pi_extra"}}),
  () => K.delete("partner:ticket:" + reference),
  () => K.set("partner:care:" + visitor, "1"),
]) {
  const inv = setup();
  mutate(inv);
  await partnerInvoice(inv, false);
  assert.deepEqual(sales(), [], String(mutate));
}
console.log("PASS no clinician, client, unpaid, off-platform, mixed, mismatched or unverified commissions");
{
  const inv = setup();
  inv.total_excluding_tax = null;
  inv.total_taxes = [{amount:53},{amount:7}];
  await partnerInvoice(inv, false);
  assert.equal(sales()[0].gross, 939);
  const original = sessions;
  const late = setup();
  sessions = [];
  await assert.rejects(() => partnerInvoice(late, false));
  sessions = original;
  await partnerInvoice(late, false);
  assert.equal(sales().length, 1);
  console.log("PASS tax breakdown fallback and a new invoice before its Checkout Session is visible");
}
{
  const inv = setup();
  for (down of ["kv", "/v1/checkout/sessions", "/v1/invoice_payments"]) {
    await assert.rejects(() => partnerInvoice(inv, false));
    assert.deepEqual(sales(), []);
  }
  down = "";
  await partnerInvoice(inv, false);
  assert.equal(sales().length, 1);
}
{
  const first = setup();
  sessions[0].status = "open";
  await assert.rejects(() => partnerInvoice(first, false));
  sessions[0].status = "complete";
  await partnerInvoice(first, false);
  assert.equal(sales().length, 1);
  const next = setup();
  delete process.env.SONA_PARENT_SUB_LINK_ID;
  await partnerInvoice(next, false);
  assert.equal(calls.length, 0);
  assert.equal(sales().length, 0);
}
console.log("PASS transient error propagation, invoice before checkout completion, offer disabled");

// Confirm the production webhook reaches this path only after verification
// and asks Stripe to redeliver transient failures, even without a CRM.
{
  const { POST } = load("@/app/api/stripe/webhook/route");
  const Stripe = require("stripe");
  const { NextRequest } = require("next/server");
  const stripe = new Stripe("sk_test_unused");
  delete process.env.LEAD_WEBHOOK_URL;
  const secret = process.env.STRIPE_WEBHOOK_SECRET = "whsec_test_invoice";
  const inv = setup();
  async function send(event, signed = true) {
    const payload = JSON.stringify({object:"event", type:"invoice.paid", livemode:false, id:event, data:{object:inv}});
    const signature = stripe.webhooks.generateTestHeaderString({payload, secret: signed ? secret : "whsec_wrong"});
    return POST(new NextRequest("https://app.speaksona.com/api/stripe/webhook", {
      method:"POST", headers:{"stripe-signature":signature}, body:payload,
    }));
  }
  assert.equal((await send("evt_unverified", false)).status, 400);
  assert.deepEqual(calls, []);
  process.env.SONA_PARTNERS = "0";
  assert.equal((await send("evt_off")).status, 200);
  assert.deepEqual(calls, [], "a configured Stripe link alone cannot activate commissions");
  process.env.SONA_PARTNERS = "1";
  down = "/v1/checkout/sessions";
  assert.equal((await send("evt_invoice")).status, 503);
  down = "";
  assert.equal((await send("evt_invoice")).status, 200);
  assert.equal((await send("evt_same_payment")).status, 200);
  assert.equal(sales().length, 1);
  console.log("PASS signed invoice.paid, signature failure, Stripe retry and idempotence across event IDs");
}
