// STRIPEHOOK1: Stripe tells GoHighLevel about Sona Pro (Travis, 17 Nov 2026:
// "add the stripe webhook too"). Played against the real route, the real
// Stripe signature check, an in-memory store behind the real kvCmd and a fake
// GoHighLevel webhook:
//   - only a correctly signed event gets in; no secret is a 503;
//   - only Sona Pro subscriptions say anything; a family plan, a retired
//     yearly clinician plan and an unrelated event are left alone;
//   - start (trial or paid), trial turned paid, a monthly renewal (never the
//     first charge), cancel, take-back, payment problem and the end each send
//     one line with the clinician's own email, nothing about money;
//   - the same event twice sends once; a start the checkout return already
//     told GoHighLevel about is not told again (the shared slpcrm-pro mark);
//   - GoHighLevel refusing gives the marks back and answers 503, so Stripe's
//     retry sends it.
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import path from "node:path";

const require = createRequire(import.meta.url);
const ts = require("typescript");
const Stripe = require("stripe");
const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const { NextRequest } = require(path.join(REPO, "node_modules/next/server"));
let fails = 0, passes = 0;
const ok = (name, cond, info) => {
  if (cond) { passes++; console.log("PASS " + name); }
  else { fails++; console.log("FAIL " + name + (info === undefined ? "" : "  → " + JSON.stringify(info).slice(0, 600))); }
};

function loadTs(file, cache = new Map()) {
  if (cache.has(file)) return cache.get(file).exports;
  const mod = { exports: {} }; cache.set(file, mod);
  const js = ts.transpileModule(readFileSync(file, "utf8"), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true } }).outputText;
  const req = (s) => (s.startsWith("@/") ? loadTs(path.join(REPO, s.slice(2) + ".ts"), cache)
    : s === "next/server" ? require(path.join(REPO, "node_modules/next/server")) : require(s));
  new Function("require", "module", "exports", js)(req, mod, mod.exports);
  return mod.exports;
}

const KV_URL = "https://kv.stripehook.test.invalid";
const HOOK = "https://services.leadconnectorhq.com/hooks/TEST/webhook-trigger/TEST";
const K = new Map();
let kvDown = false, crmStatus = 200, stripeDown = false, CUST_EMAIL = "New@Clinic.org", mailStatus = 200, LINE_ITEMS = [];
const SENT = [], STRIPE = [], MAILS = [];
globalThis.fetch = async (url, init = {}) => {
  const u = String(url);
  if (u === KV_URL) {
    if (kvDown) return new Response("{}", { status: 503 });
    const [op, ...a] = JSON.parse(init.body);
    let result = null;
    if (op === "MGET") result = a.map(k => K.get(k) ?? null);
    else if (op === "LRANGE") result = (K.get(a[0]) || []).slice(a[1],a[2]+1);
    else if (op === "ZADD") {
      const set = K.get(a[0]) || new Set();
      set.add(a[2]); K.set(a[0],set); result=1;
    }
    else if (op === "ZREVRANGE") result = [...(K.get(a[0]) || [])].reverse().slice(a[1],a[2]+1);
    else if (op === "EVAL" && a[0].startsWith("-- rl:incr")) result = 1;
    else if (op === "EVAL" && a[0].startsWith("-- slpacct:update")) {
      if (K.get(a[2])===a[3]) { K.set(a[2],a[4]); result="OK"; }
    }
    else if (op === "EVAL" && a[0].startsWith("-- partner:refund")) {
      K.set(a[2],String(Math.max(Number(K.get(a[2])||0),Number(a[3])))); result=1;
    }
    else if (op === "EVAL" && a[0].startsWith("-- partner:decide")) {
      const [,,sale,refund,full,care,client,owner,raw,amt,email,next,mode] = a;
      result = 0;
      if (K.get(sale)===raw && (K.get(refund)||"0")===amt && K.get(owner)===email &&
          (mode!=="payable" || ![full,care,client].some(k=>K.has(k)))) {
        K.set(sale,next); result=1;
      }
    }
    else if (op === "SET") { if (a.includes("NX") && K.has(a[0])) result = null; else { K.set(a[0], String(a[1])); result = "OK"; } }
    else if (op === "DEL") result = K.delete(a[0]) ? 1 : 0;
    else if (op === "GET") result = K.get(a[0]) ?? null;
    else if (op === "SISMEMBER" || op === "SMEMBERS") result = op === "SMEMBERS" ? [] : 0;
    else if (op === "SADD") result = 0;
    else if (op === "GETDEL") { result = K.has(a[0]) ? K.get(a[0]) : null; K.delete(a[0]); }
    else if (op === "EXPIRE") result = 1;
    else if (op === "EVAL" && (String(a[0]).startsWith("-- slpbuymail:release\n") || String(a[0]).startsWith("-- parentmail:release\n"))) result = K.get(a[2]) === a[3] ? (K.delete(a[2]) ? 1 : 0) : 0;
    else if (op === "EVAL" && String(a[0]).startsWith("-- parentlife:add\n")) {
      const refundedKey = a[2], grantKey = a[3], indexKey = a[4], ref = a[5], email = a[6], at = a[7], session = a[8];
      if (K.has(refundedKey)) result = "refunded";
      else {
        let refs = [];
        if (K.has(grantKey)) {
          try { const j = JSON.parse(K.get(grantKey)); refs = String(j.refs || j.ref || "").split(",").filter(Boolean); } catch { refs = []; }
        }
        if (!refs.includes(ref)) refs.push(ref);
        K.set(grantKey, JSON.stringify({ kind: "parent-lifetime", email, ref: refs[refs.length - 1], refs: refs.join(","), session, at }));
        K.set(indexKey, email);
        result = "saved";
      }
    } else if (op === "EVAL" && String(a[0]).startsWith("-- parentlife:drop\n")) {
      const refundedKey = a[2], indexKey = a[3], ref = a[4];
      K.set(refundedKey, "1");
      const email = K.has(indexKey) ? K.get(indexKey) : "";
      if (!email) result = "noted";
      else {
        const grantKey = "parentlife:" + email;
        let refs = [];
        let raw = null;
        if (K.has(grantKey)) {
          try { raw = JSON.parse(K.get(grantKey)); refs = String(raw.refs || raw.ref || "").split(",").filter(Boolean); } catch { refs = []; }
        }
        const kept = refs.filter((x) => x !== ref);
        if (!kept.length) K.delete(grantKey);
        else K.set(grantKey, JSON.stringify({ ...(raw || {}), kind: "parent-lifetime", email, ref: kept[kept.length - 1], refs: kept.join(",") }));
        K.delete(indexKey);
        result = kept.length ? "kept" : "revoked";
      }
    } else throw new Error("fake kv does not speak " + op);
    return Response.json({ result });
  }
  if (u.startsWith("https://api.stripe.com/")) {
    const pathOnly = new URL(u).pathname;
    STRIPE.push({ method: init.method || "GET", path: pathOnly, body: String(init.body || "") });
    if (stripeDown) return new Response(JSON.stringify({ error: { message: "down" } }), { status: 500, headers: { "content-type": "application/json" } });
    if (pathOnly.startsWith("/v1/customers/")) return Response.json({ id: pathOnly.split("/").pop(), object: "customer", email: CUST_EMAIL });
    if (pathOnly.startsWith("/v1/subscriptions/")) return Response.json({ id: pathOnly.split("/").pop(), object: "subscription", metadata: {} });
    if (pathOnly.endsWith("/line_items")) return Response.json({ object: "list", data: LINE_ITEMS });
    throw new Error("fake stripe does not speak " + pathOnly);
  }
  if (u === "https://api.resend.com/emails") {
    MAILS.push(JSON.parse(init.body));
    return new Response(mailStatus === 200 ? JSON.stringify({ id: "em_" + MAILS.length }) : "{}", { status: mailStatus });
  }
  if (u.startsWith(HOOK)) {
    SENT.push({ url: u, body: JSON.parse(init.body) });
    return new Response("{}", { status: crmStatus });
  }
  if (u.endsWith("/api/lead")) return Response.json({ ok: false, captured: false });
  throw new Error("unexpected outbound call " + u);
};

const SECRET = "whsec_test_0123456789abcdef";
Object.assign(process.env, { KV_REST_API_URL: KV_URL, KV_REST_API_TOKEN: "t", LEAD_WEBHOOK_URL: HOOK, STRIPE_WEBHOOK_SECRET: SECRET,
  STRIPE_SECRET_KEY: "sk_test_fake", STRIPE_PRO_PRODUCT_IDS: "prod_GHLPRO, price_other" });
for (const k of ["RESEND_API_KEY", "GHL_API_TOKEN", "GHL_LOCATION_ID"]) delete process.env[k];
delete process.env.STRIPE_WEBHOOK_SECRET_PREV;

const route = loadTs(path.join(REPO, "app/api/stripe/webhook/route.ts"));
const { proEventFor, proProductIds, untaggedProSub } = loadTs(path.join(REPO, "lib/stripeHook.ts"));
const stripe = new Stripe("sk_test_unused");

let n = 0;
function evt(type, object, prev, livemode = true) {
  return { id: "evt_" + (++n), object: "event", type, livemode, data: { object, ...(prev ? { previous_attributes: prev } : {}) } };
}
const proSub = (over = {}) => ({ id: "sub_pro1", object: "subscription", status: "trialing", cancel_at_period_end: false, cancel_at: null,
  metadata: { plan: "slp-pro", slp: "Clin@Example.org" }, ...over });
async function post(e, secret = SECRET) {
  const raw = JSON.stringify(e);
  const sig = stripe.webhooks.generateTestHeaderString({ payload: raw, secret });
  const req = new NextRequest("https://www.speaksona.com/api/stripe/webhook", { method: "POST", body: raw, headers: { "stripe-signature": sig, "content-type": "application/json" } });
  const r = await route.POST(req);
  return { status: r.status, j: await r.json() };
}
const reset = () => { K.clear(); SENT.length = 0; STRIPE.length = 0; MAILS.length = 0; kvDown = false; crmStatus = 200; stripeDown = false; CUST_EMAIL = "New@Clinic.org"; mailStatus = 200; LINE_ITEMS = []; };

// ── the meaning of each event (no network) ──
{
  const m = (type, o, prev) => proEventFor(evt(type, o, prev));
  ok("created on a trial is a start on the trial", m("customer.subscription.created", proSub())?.plan === "trial");
  ok("created paid is a paid start", m("customer.subscription.created", proSub({ status: "active" }))?.plan === "paid");
  ok("the address is the clinician's own, lower case", m("customer.subscription.created", proSub())?.email === "clin@example.org");
  ok("trial to active is converted", m("customer.subscription.updated", proSub({ status: "active" }), { status: "trialing" })?.event === "converted");
  ok("cancel at period end is cancelled", m("customer.subscription.updated", proSub({ status: "active", cancel_at_period_end: true }), { cancel_at_period_end: false })?.event === "cancelled");
  ok("cancel_at set is cancelled too", m("customer.subscription.updated", proSub({ status: "active", cancel_at: 1900000000 }), { cancel_at: null })?.event === "cancelled");
  ok("a cancel taken back is resumed", m("customer.subscription.updated", proSub({ status: "active" }), { cancel_at_period_end: true })?.event === "resumed");
  ok("past due is a payment problem", m("customer.subscription.updated", proSub({ status: "past_due" }), { status: "active" })?.event === "payment-problem");
  ok("an update that changes nothing we care about says nothing", m("customer.subscription.updated", proSub({ status: "active" }), { items: {} }) === null);
  ok("deleted is ended", m("customer.subscription.deleted", proSub({ status: "canceled" }))?.event === "ended");
  const inv = (over) => ({ object: "invoice", billing_reason: "subscription_cycle", amount_paid: 1999, subscription: "sub_pro1",
    parent: { subscription_details: { metadata: { plan: "slp-pro", slp: "clin@example.org" }, subscription: "sub_pro1" } }, ...over });
  ok("a monthly charge is renewed", m("invoice.paid", inv())?.event === "renewed");
  ok("the old invoice shape is read too", m("invoice.paid", inv({ parent: null, subscription_details: { metadata: { plan: "slp-pro", slp: "clin@example.org" } } }))?.event === "renewed");
  ok("the first charge is not a renewal", m("invoice.paid", inv({ billing_reason: "subscription_create" })) === null);
  ok("a $0 invoice is not a renewal", m("invoice.paid", inv({ amount_paid: 0 })) === null);
  ok("a family plan says nothing", m("customer.subscription.created", proSub({ metadata: { plan: "family", email: "mom@example.org" } })) === null);
  ok("a retired yearly clinician plan says nothing", m("customer.subscription.created", proSub({ metadata: { plan: "slp-self", slp: "clin@example.org" } })) === null);
  ok("a Pro sub with no clinician says nothing", m("customer.subscription.created", proSub({ metadata: { plan: "slp-pro" } })) === null);
  ok("an unrelated event says nothing", m("charge.refunded", { object: "charge" }) === null);
}

// ── the route ──
reset();
{
  const start = evt("customer.subscription.created", proSub());
  let r = await post(start);
  ok("a signed start is sent", r.status === 200 && r.j.sent === true, r);
  ok("one line reached GoHighLevel", SENT.length === 1);
  const b = SENT[0]?.body || {};
  ok("it says who and what, nothing else", JSON.stringify(Object.keys(b).sort()) === JSON.stringify(["at", "email", "event", "plan", "role", "source", "summary"]) &&
    b.email === "clin@example.org" && b.role === "slp" && b.source === "sona-pro" && b.event === "started" && b.plan === "trial", b);
  ok("the email rides in the address too", SENT[0]?.url === HOOK + "?email=clin%40example.org", SENT[0]?.url);
  ok("the start is marked for the checkout return", K.get("slpcrm-pro:sub_pro1") === "trial");

  r = await post(start);
  ok("the same event again sends nothing", r.j.ignored === "duplicate" && SENT.length === 1, r);

  reset(); K.set("slpcrm-pro:sub_pro1", "trial");
  r = await post(evt("customer.subscription.created", proSub()));
  ok("a start the checkout return already told is not told again", r.j.ignored === "already-told" && SENT.length === 0, r);

  reset();
  r = await post(evt("customer.subscription.created", proSub()), "whsec_someone_else_0123");
  ok("a wrong signature is refused", r.status === 400 && SENT.length === 0, r);

  reset();
  const raw = JSON.stringify(evt("customer.subscription.created", proSub()));
  const req = new NextRequest("https://www.speaksona.com/api/stripe/webhook", { method: "POST", body: raw, headers: { "content-type": "application/json" } });
  ok("no signature is refused", (await route.POST(req)).status === 400 && SENT.length === 0);

  reset();
  r = await post(evt("customer.subscription.created", proSub({ metadata: { plan: "family" } })));
  ok("a family subscription is ignored, nothing kept", r.j.ignored === "not-sona-pro" && SENT.length === 0 && K.size === 0, r);

  reset(); crmStatus = 500;
  const e = evt("customer.subscription.deleted", proSub({ status: "canceled" }));
  r = await post(e);
  ok("GoHighLevel refusing is a 503", r.status === 503, r);
  ok("…and the mark is given back", !K.has("stripe:evt:" + e.id));
  crmStatus = 200;
  r = await post(e);
  ok("…so Stripe's retry sends it", r.j.sent === true && SENT.at(-1)?.body.event === "ended", r);

  reset(); kvDown = true;
  r = await post(evt("customer.subscription.created", proSub()));
  ok("a store that does not answer is a 503, nothing sent", r.status === 503 && SENT.length === 0, r);

  reset();
  const save = process.env.STRIPE_WEBHOOK_SECRET; delete process.env.STRIPE_WEBHOOK_SECRET;
  r = await post(evt("customer.subscription.created", proSub()));
  ok("no secret set is a 503", r.status === 503 && SENT.length === 0, r);
  process.env.STRIPE_WEBHOOK_SECRET = save;

  reset();
  process.env.STRIPE_WEBHOOK_SECRET_PREV = save; process.env.STRIPE_WEBHOOK_SECRET = "whsec_new_secret_abcdef01";
  r = await post(evt("customer.subscription.created", proSub()), save);
  ok("the previous secret still works during a change", r.j.sent === true, r);
  process.env.STRIPE_WEBHOOK_SECRET = save; delete process.env.STRIPE_WEBHOOK_SECRET_PREV;

  const g = await (await route.GET()).json();
  ok("the health check says only yes or no", g.secret === true && g.crm === true && !JSON.stringify(g).includes("whsec"), g);
}

// ── GHLPRO1: Sona Pro bought on the GoHighLevel checkout ──
{
  const ids = proProductIds();
  ok("the product list keeps only Stripe ids", ids.has("prod_GHLPRO") && ids.has("price_other") && ids.size === 2 && proProductIds("junk, ,prod_x y").size === 0);
  const ghlSub = (over = {}) => ({ id: "sub_ghl1", object: "subscription", status: "trialing", customer: "cus_1", cancel_at_period_end: false, cancel_at: null,
    metadata: {}, items: { data: [{ price: { id: "price_ghl", product: "prod_GHLPRO" } }] }, ...over });
  ok("a subscription for the listed product is Sona Pro", untaggedProSub(ghlSub(), ids));
  ok("…matched by price id too", untaggedProSub(ghlSub({ items: { data: [{ price: { id: "price_other", product: "prod_x" } }] } }), ids));
  ok("another product is not", !untaggedProSub(ghlSub({ items: { data: [{ price: { id: "price_x", product: "prod_family" } }] } }), ids));
  ok("one already stamped is never claimed again", !untaggedProSub(ghlSub({ metadata: { plan: "family" } }), ids));
  ok("with no list, nothing is claimed", !untaggedProSub(ghlSub(), proProductIds("")));

  reset();
  const r = await post(evt("customer.subscription.created", ghlSub()));
  ok("a GoHighLevel start is claimed and sent", r.status === 200 && r.j.sent === true, r);
  const upd = STRIPE.find((x) => x.method === "POST" && x.path === "/v1/subscriptions/sub_ghl1");
  ok("…the subscription is stamped plan slp-pro, the customer's own email", !!upd && upd.body.includes("metadata[plan]=slp-pro") && upd.body.includes("metadata[slp]=new%40clinic.org"), STRIPE);
  ok("…GoHighLevel hears a Sona Pro trial for that email", SENT.length === 1 && SENT[0].body.email === "new@clinic.org" && SENT[0].body.event === "started" && SENT[0].body.plan === "trial", SENT);
  ok("…a sign-in link is made for that email, once", K.get("slpghlmail:sub_ghl1") === "1" && [...K.entries()].some(([k, v]) => k.startsWith("slptok:") && v === "new@clinic.org"));
  ok("…and any cached 'no plan' for them is dropped", !K.has("slpplan-pro:new@clinic.org"));
  const toks = [...K.keys()].filter((k) => k.startsWith("slptok:")).length;
  await post(evt("customer.subscription.created", ghlSub()));
  ok("a second delivery sends no second sign-in link", [...K.keys()].filter((k) => k.startsWith("slptok:")).length === toks);

  reset(); stripeDown = true;
  const r2 = await post(evt("customer.subscription.created", ghlSub()));
  ok("Stripe not answering the claim is a 503, nothing sent or marked", r2.status === 503 && SENT.length === 0 && !K.has("slpghlmail:sub_ghl1"), r2);

  reset(); CUST_EMAIL = "";
  const r3 = await post(evt("customer.subscription.created", ghlSub()));
  ok("a customer with no email is left alone", r3.j.ignored === "not-sona-pro" && !STRIPE.some((x) => x.method === "POST") && SENT.length === 0, r3);

  reset();
  await post(evt("customer.subscription.created", ghlSub({ items: { data: [{ price: { id: "price_x", product: "prod_family" } }] } })));
  ok("another product's subscription is never touched", STRIPE.length === 0 && SENT.length === 0);
}

// ── BUYNOW1: a Sona Pro bought on /plans, whose buyer never came back ──
{
  process.env.RESEND_API_KEY = "re_test_fake";
  const { readFreeDashboardSignup } = loadTs(path.join(REPO, "lib/slpAuth.ts"));
  const plansSub = (over = {}) => proSub({ id: "sub_plans1", status: "active", metadata: { plan: "slp-pro", slp: "Buyer@Clinic.org", from: "plans", ref: "abcd2345" }, ...over });
  const toks = () => [...K.entries()].filter(([k]) => k.startsWith("slptok:"));

  reset();
  K.set("slpplan-pro:buyer@clinic.org", JSON.stringify({ none: true }));
  let r = await post(evt("customer.subscription.created", plansSub()));
  const pend = toks().length === 1 ? readFreeDashboardSignup(String(toks()[0][1])) : null;
  ok("a /plans start emails its sign-in link from the webhook, once, marked sent for the subscription",
    r.status === 200 && MAILS.length === 1 && JSON.stringify(MAILS[0].to) === JSON.stringify(["buyer@clinic.org"]) && K.get("slpbuymail:sub_plans1") === "sent", [r, MAILS.length]);
  ok("…its link is the sign-up door's, carrying the referral code", !!pend && pend.email === "buyer@clinic.org" && pend.ref === "abcd2345" && pend.source === "plans-checkout", pend);
  ok("…any cached 'no plan' is dropped, and GoHighLevel still hears the start", !K.has("slpplan-pro:buyer@clinic.org") && SENT.length === 1 && SENT[0].body.event === "started");
  await post(evt("customer.subscription.created", plansSub()));
  await post(evt("customer.subscription.updated", plansSub(), { status: "incomplete" }));
  ok("a second delivery, or the return page having sent it, sends no second email", MAILS.length === 1 && toks().length === 1);

  reset();
  await post(evt("customer.subscription.updated", plansSub(), { items: {} }));
  await post(evt("customer.subscription.updated", plansSub({ status: "past_due" }), { status: "active" }));
  await post(evt("customer.subscription.created", plansSub({ status: "incomplete" })));
  ok("a renewal, a payment problem or a plan not on yet sends nothing", MAILS.length === 0 && !K.has("slpbuymail:sub_plans1"));
  r = await post(evt("customer.subscription.updated", plansSub(), { status: "incomplete" }));
  ok("…and a card that needed a second step sends it once the plan comes on", r.status === 200 && MAILS.length === 1 && K.get("slpbuymail:sub_plans1") === "sent");

  reset();
  await post(evt("customer.subscription.created", proSub({ id: "sub_dash1", status: "active", metadata: { plan: "slp-pro", slp: "dash@clinic.org" } })));
  ok("a dashboard checkout (signed in) is never emailed from here", MAILS.length === 0 && !K.has("slpbuymail:sub_dash1"));

  reset();
  r = await post(evt("customer.subscription.updated", proSub({ id: "sub_old317", status: "active", metadata: { plan: "slp-pro", slp: "old@clinic.org", source: "plans" } }), { status: "incomplete" }));
  ok("a checkout from #317's first cut (source: plans) that comes on is emailed the same way",
    r.status === 200 && MAILS.length === 1 && JSON.stringify(MAILS[0].to) === JSON.stringify(["old@clinic.org"]) && K.get("slpbuymail:sub_old317") === "sent");

  reset(); mailStatus = 500;
  r = await post(evt("customer.subscription.created", plansSub()));
  ok("an email that did not go is a 503 (Stripe tries again), the mark given back, GoHighLevel not told yet",
    r.status === 503 && !K.has("slpbuymail:sub_plans1") && SENT.length === 0, r);
  mailStatus = 200;
  r = await post(evt("customer.subscription.created", plansSub()));
  ok("…and Stripe's retry sends it", r.status === 200 && MAILS.length === 2 && K.get("slpbuymail:sub_plans1") === "sent" && SENT.length === 1, [r, MAILS.length]);

  reset(); K.set("slpbuymail:sub_plans1", "held-by-the-return-page");
  r = await post(evt("customer.subscription.created", plansSub()));
  ok("while the return page is sending it, the webhook sends nothing and answers 503, so Stripe asks again",
    r.status === 503 && MAILS.length === 0 && K.get("slpbuymail:sub_plans1") === "held-by-the-return-page", r);

  // NO EMAIL ON /plans (26 Nov 2026): the checkout carried none, so the
  // owner is the Stripe customer's email, stamped before anything else.
  reset(); K.set("slpplan-pro:new@clinic.org", JSON.stringify({ none: true }));
  const noOwner = proSub({ id: "sub_noemail1", status: "trialing", customer: "cus_ne1", metadata: { plan: "slp-pro", from: "plans" } });
  r = await post(evt("customer.subscription.created", noOwner));
  const stamp = STRIPE.find((x) => x.method === "POST" && x.path === "/v1/subscriptions/sub_noemail1");
  ok("a /plans start with no email takes the Stripe customer's email as its owner, stamps it, and emails its sign-in link there",
    r.status === 200 && !!stamp && stamp.body.includes("metadata[slp]=new%40clinic.org") && !stamp.body.includes("metadata[plan]") &&
    MAILS.length === 1 && JSON.stringify(MAILS[0].to) === JSON.stringify(["new@clinic.org"]) && K.get("slpbuymail:sub_noemail1") === "sent" &&
    !K.has("slpplan-pro:new@clinic.org"), [r, stamp, MAILS.length]);
  reset(); stripeDown = true;
  r = await post(evt("customer.subscription.created", proSub({ id: "sub_noemail2", status: "trialing", customer: "cus_ne2", metadata: { plan: "slp-pro", from: "plans" } })));
  ok("…and Stripe not answering is a 503, nothing sent", r.status === 503 && MAILS.length === 0 && !K.has("slpbuymail:sub_noemail2"), r);
  stripeDown = false;
  delete process.env.RESEND_API_KEY;
}

// ── a Stripe payment becomes a Sona login (10 Dec 2026) ──
// The $27 parent lifetime payment link, and a Sona Pro checkout that never
// signed anyone in. One grant, one email, a retry does not repeat either.
{
  process.env.RESEND_API_KEY = "re_test_fake";
  const { readLifetime, lifetimeIds, isLifetimeGrant, parentLifeKey } = loadTs(path.join(REPO, "lib/stripePurchase.ts"));
  const { parentTokKey } = loadTs(path.join(REPO, "lib/parentWelcome.ts"));
  const welcome = loadTs(path.join(REPO, "app/api/family/welcome/route.ts"));
  const ids = lifetimeIds();
  ok("the live $27 price, product and payment link are the default mapping",
    ids.has("prod_ViHc2rxApucCcP") && ids.has("price_1Ugr3MEg0RAWkp6ZqwJq9gQt") && ids.has("plink_1UlFeaEg0RAWkp6ZTdItxVnH"));
  const life = (over = {}) => ({
    id: "cs_life1", object: "checkout.session", mode: "payment", payment_status: "paid", status: "complete",
    customer_details: { email: "Parent.Buyer@example.com" }, payment_intent: "pi_life1",
    payment_link: "plink_1UlFeaEg0RAWkp6ZTdItxVnH", amount_total: 2700, currency: "usd", metadata: {},
    client_reference_id: "someone.else@example.com", ...over,
  });

  reset();
  let r = await post(evt("checkout.session.completed", life()));
  const grant = K.get(parentLifeKey("parent.buyer@example.com"));
  const mail = MAILS[0] || {};
  const tok = String(mail.text || "").match(/https:\/\/app\.speaksona\.com\/api\/family\/welcome\?token=([^\s]+)/);
  const token = tok ? decodeURIComponent(tok[1]) : "";
  ok("a paid $27 payment link grants lifetime access for the checkout email, not client_reference_id",
    r.status === 200 && r.j.sent === true && isLifetimeGrant(grant) && JSON.parse(grant).ref === "pi_life1" &&
    K.get("parentlife:ref:pi_life1") === "parent.buyer@example.com" && !K.has("parentlife:someone.else@example.com"), r);
  ok("…and Resend gets one welcome from Rachel, with the app steps and a one-time link, and no password",
    MAILS.length === 1 && JSON.stringify(mail.to) === JSON.stringify(["parent.buyer@example.com"]) &&
    /rachel@speaksona\.com/.test(mail.from) && mail.reply_to === "rachel@speaksona.com" &&
    /iPhone/.test(mail.text) && /iPad/.test(mail.text) && /Settings/.test(mail.text) && /Restore access/.test(mail.text) &&
    /apps\.apple\.com/.test(mail.text) && token && K.get(parentTokKey(token)) === "parent.buyer@example.com" &&
    !/password/i.test(mail.text + mail.html) && SENT.length === 0, mail.subject);
  ok("…the price was known from the payment link, so Stripe was not asked for line items",
    !STRIPE.some((x) => x.path.endsWith("/line_items")));
  await post(evt("checkout.session.completed", life()));
  ok("Stripe's retry does not grant twice or email twice", MAILS.length === 1 && [...K.keys()].filter((k) => k.startsWith("parenttok:")).length === 1);

  const page = await welcome.GET(new NextRequest("https://app.speaksona.com/api/family/welcome?token=" + encodeURIComponent(token)));
  const getHtml = await page.text();
  ok("opening the link does not spend it, and shows the email to type into the app",
    page.status === 200 && getHtml.includes("Parent.Buyer@example.com") === false && getHtml.includes("parent.buyer@example.com") &&
    /Settings/.test(getHtml) && /Restore/.test(getHtml) && K.get(parentTokKey(token)) === "parent.buyer@example.com");
  const posted = await welcome.POST(new NextRequest("https://app.speaksona.com/api/family/welcome?token=" + encodeURIComponent(token), { method: "POST", headers: { origin: "https://app.speaksona.com" } }));
  const postHtml = await posted.text();
  ok("the button turns Sona on in that browser and spends the link",
    posted.status === 200 && /sona\.sub\.v1/.test(postHtml) && /active:true/.test(postHtml) && postHtml.includes("parent.buyer@example.com") &&
    !K.has(parentTokKey(token)));
  const again = await welcome.POST(new NextRequest("https://app.speaksona.com/api/family/welcome?token=" + encodeURIComponent(token), { method: "POST", headers: { origin: "https://app.speaksona.com" } }));
  const againHtml = await again.text();
  ok("a second press says the link has expired and does not sign another browser in",
    againHtml.includes("expired") && !/sona\.sub\.v1/.test(againHtml));

  r = await post(evt("charge.refunded", { object: "charge", refunded: false, amount: 2700, amount_refunded: 500, payment_intent: "pi_life1" }));
  ok("a partial refund leaves the access in place", r.j.ignored === "not-ours" && isLifetimeGrant(K.get(parentLifeKey("parent.buyer@example.com"))));
  r = await post(evt("charge.refunded", { object: "charge", refunded: true, amount: 2700, amount_refunded: 2700, payment_intent: "pi_life1" }));
  ok("a full refund removes the access and remembers the payment",
    r.j.ignored === "revoked" && !K.has(parentLifeKey("parent.buyer@example.com")) && !K.has("parentlife:ref:pi_life1") && K.get("parentlife:refunded:pi_life1") === "1", r);
  const againPaid = MAILS.length;
  r = await post(evt("checkout.session.completed", life()));
  ok("a retry of that checkout after the refund does not give the access back",
    r.j.ignored === "refunded" && !isLifetimeGrant(K.get(parentLifeKey("parent.buyer@example.com"))) && MAILS.length === againPaid, r);

  reset(); LINE_ITEMS = [{ price: { id: "price_1Ugr3MEg0RAWkp6ZqwJq9gQt", product: "prod_ViHc2rxApucCcP" } }];
  r = await post(evt("checkout.session.completed", life({ id: "cs_byprice", payment_intent: "pi_byprice", payment_link: null, customer_details: { email: "price.buyer@example.com" } })));
  ok("the same purchase is recognized by its price when the event has no line items of its own",
    r.j.sent === true && isLifetimeGrant(K.get(parentLifeKey("price.buyer@example.com"))) && STRIPE.some((x) => x.path.endsWith("/line_items")), r);

  reset(); LINE_ITEMS = [{ price: { id: "price_other", product: "prod_other" } }];
  r = await post(evt("checkout.session.completed", life({ id: "cs_other", payment_intent: "pi_other", payment_link: null, metadata: {}, amount_total: 2700 })));
  ok("twenty-seven dollars on some other product is not lifetime access",
    r.j.ignored === "not-ours" && MAILS.length === 0 && ![...K.keys()].some((k) => k.startsWith("parentlife:") && !k.startsWith("parentlife:refunded:")), r);

  reset();
  r = await post(evt("charge.refunded", { object: "charge", refunded: true, payment_intent: "pi_early" }));
  ok("a refund that arrives before the checkout is remembered", r.j.ignored === "refunded" && K.get("parentlife:refunded:pi_early") === "1", r);
  r = await post(evt("checkout.session.completed", life({ id: "cs_early", payment_intent: "pi_early" })));
  ok("…and the checkout that follows does not grant access",
    r.j.ignored === "refunded" && !isLifetimeGrant(K.get(parentLifeKey("parent.buyer@example.com"))) && MAILS.length === 0, r);

  reset();
  await post(evt("checkout.session.completed", life({ id: "cs_twice1", payment_intent: "pi_twice1" })));
  r = await post(evt("checkout.session.completed", life({ id: "cs_twice2", payment_intent: "pi_twice2" })));
  const both = JSON.parse(K.get(parentLifeKey("parent.buyer@example.com")) || "{}");
  ok("a second payment on the same email is kept beside the first",
    r.j.sent === true && both.refs === "pi_twice1,pi_twice2", both);
  r = await post(evt("charge.refunded", { object: "charge", refunded: true, payment_intent: "pi_twice1" }));
  const left = JSON.parse(K.get(parentLifeKey("parent.buyer@example.com")) || "{}");
  ok("refunding the first payment leaves the second payment's access",
    r.j.ignored === "kept" && left.refs === "pi_twice2" && isLifetimeGrant(K.get(parentLifeKey("parent.buyer@example.com"))), left);

  reset();
  process.env.STRIPE_LIFETIME_IDS = "";
  r = await post(evt("checkout.session.completed", life({ id: "cs_meta", payment_intent: "pi_meta", payment_link: null, metadata: { plan: "parent-lifetime" }, line_items: { data: [] } })));
  ok("metadata plan parent-lifetime matches even with the id list turned off",
    r.j.sent === true && isLifetimeGrant(K.get(parentLifeKey("parent.buyer@example.com"))));
  delete process.env.STRIPE_LIFETIME_IDS;

  reset();
  r = await post(evt("checkout.session.completed", life({ mode: "subscription", status: "complete", subscription: "sub_notlife", metadata: { plan: "family" } })));
  ok("a subscription checkout is never the parent lifetime grant",
    r.j.ignored === "not-ours" && MAILS.length === 0 && ![...K.keys()].some((k) => k.startsWith("parentlife:")));

  reset();
  r = await post(evt("checkout.session.completed", life({ payment_status: "unpaid" })));
  ok("an unpaid session grants nothing", r.j.ignored === "not-ours" && MAILS.length === 0);

  reset(); CUST_EMAIL = "retrieved.parent@example.com";
  r = await post(evt("checkout.session.completed", life({ id: "cs_cust", payment_intent: "pi_cust", customer_details: null, customer_email: null, customer: "cus_retrieved" })));
  ok("with no address on the session, the Stripe customer's email is the buyer",
    r.j.sent === true && JSON.stringify((MAILS[0] || {}).to) === JSON.stringify(["retrieved.parent@example.com"]), r);

  reset(); CUST_EMAIL = "";
  r = await post(evt("checkout.session.completed", life({ id: "cs_nobody", payment_intent: "pi_nobody", customer_details: null, customer_email: null, customer: "cus_nobody" })));
  ok("a payment with no email is left alone", r.j.ignored === "no-email" && MAILS.length === 0 && !STRIPE.some((x) => x.method === "POST"), r);

  reset(); stripeDown = true; CUST_EMAIL = "down@example.com";
  r = await post(evt("checkout.session.completed", life({ id: "cs_down", payment_intent: "pi_down", customer_details: null, customer: "cus_down" })));
  ok("Stripe not answering for the buyer is a 503, and nothing is granted",
    r.status === 503 && MAILS.length === 0 && ![...K.keys()].some((k) => k.startsWith("parentlife:")), r);

  reset(); mailStatus = 500;
  r = await post(evt("checkout.session.completed", life({ id: "cs_mailfail", payment_intent: "pi_mailfail" })));
  const failedLink = String((MAILS[0] || {}).text || "").match(/token=([^\s]+)/);
  ok("an email that did not go is a 503, the grant and the link are kept, and the send mark is given back",
    r.status === 503 && isLifetimeGrant(K.get(parentLifeKey("parent.buyer@example.com"))) && !K.has("parentmail:pi_mailfail") &&
    !!failedLink && K.get("parentmail:token:pi_mailfail") === decodeURIComponent(failedLink[1]), r);
  mailStatus = 200;
  r = await post(evt("checkout.session.completed", life({ id: "cs_mailfail", payment_intent: "pi_mailfail" })));
  const retriedLink = String((MAILS[1] || {}).text || "").match(/token=([^\s]+)/);
  ok("…and Stripe's retry sends the same link",
    r.status === 200 && r.j.sent === true && MAILS.length === 2 && K.get("parentmail:pi_mailfail") === "sent" &&
    !!retriedLink && retriedLink[1] === failedLink[1], [r, MAILS.length]);

  reset();
  process.env.GHL_API_TOKEN = "ghl-test"; process.env.GHL_LOCATION_ID = "loc-test";
  r = await post(evt("checkout.session.completed", life({ id: "cs_resend", payment_intent: "pi_resend" })));
  ok("the welcome goes through Resend even when GoHighLevel is configured",
    r.j.sent === true && MAILS.length === 1 && /rachel@speaksona\.com/.test((MAILS[0] || {}).from));
  delete process.env.GHL_API_TOKEN; delete process.env.GHL_LOCATION_ID;

  reset();
  const saveEnv = process.env.VERCEL_ENV; process.env.VERCEL_ENV = "production";
  r = await post(evt("checkout.session.completed", life({ id: "cs_testmode", payment_intent: "pi_testmode" }), undefined, false));
  ok("a test-mode payment is ignored on production", r.j.ignored === "test-mode" && MAILS.length === 0);
  if (saveEnv === undefined) delete process.env.VERCEL_ENV; else process.env.VERCEL_ENV = saveEnv;

  // Sona Pro from a payment link: no signed-in dashboard, so stamp the buyer and email the sign-in link.
  const { readFreeDashboardSignup } = loadTs(path.join(REPO, "lib/slpAuth.ts"));
  reset(); CUST_EMAIL = "created.link@example.com";
  r = await post(evt("customer.subscription.created", proSub({ id: "sub_createdlink", status: "active", customer: "cus_cl", metadata: { plan: "slp-pro" } })));
  const stamp = STRIPE.find((x) => x.method === "POST" && x.path === "/v1/subscriptions/sub_createdlink");
  const proMail = MAILS[0] || {};
  const pend = [...K.entries()].filter(([k]) => k.startsWith("slptok:")).map(([, v]) => readFreeDashboardSignup(String(v))).find((p) => p && p.email);
  ok("a Sona Pro subscription with no buyer is stamped with the Stripe customer's email and emailed a sign-in link",
    r.status === 200 && !!stamp && stamp.body.includes("metadata[slp]=created.link%40example.com") && stamp.body.includes("metadata[source]=link") &&
    MAILS.length === 1 && JSON.stringify(proMail.to) === JSON.stringify(["created.link@example.com"]) &&
    !!pend && pend.email === "created.link@example.com" && K.get("slpbuymail:sub_createdlink") === "sent" &&
    !K.has("slpacct:created.link@example.com"), [r, stamp && stamp.body, MAILS.length]);
  ok("…and GoHighLevel hears the start for that clinician",
    SENT.length === 1 && SENT[0].body.email === "created.link@example.com" && SENT[0].body.event === "started");
  await post(evt("customer.subscription.created", proSub({ id: "sub_createdlink", status: "active", customer: "cus_cl", metadata: { plan: "slp-pro", slp: "created.link@example.com", source: "link" } })));
  ok("a second delivery does not send a second sign-in link", MAILS.length === 1);

  reset();
  const existing = JSON.stringify({ email: "link.buyer@clinic.org", code: "KEEPME", terms: "pro-2026-11-12" });
  K.set("slpacct:link.buyer@clinic.org", existing);
  K.set("slpplan-pro:link.buyer@clinic.org", JSON.stringify({ none: true }));
  r = await post(evt("checkout.session.completed", {
    id: "cs_prolink1", object: "checkout.session", mode: "subscription", status: "complete", payment_status: "paid", amount_total: 1999,
    customer_details: { email: "Link.Buyer@clinic.org" }, subscription: "sub_prolink1", payment_link: "plink_pro_test", metadata: { plan: "slp-pro" },
  }));
  ok("a Sona Pro payment-link checkout stamps the subscription, emails the sign-in link, and does not rewrite an account that already exists",
    r.status === 200 && r.j.sent === true && K.get("slpacct:link.buyer@clinic.org") === existing && !K.has("slpplan-pro:link.buyer@clinic.org") &&
    STRIPE.some((x) => x.method === "POST" && x.path === "/v1/subscriptions/sub_prolink1" && x.body.includes("metadata[slp]=link.buyer%40clinic.org")) &&
    MAILS.length === 1 && JSON.stringify(MAILS[0].to) === JSON.stringify(["link.buyer@clinic.org"]) && K.get("slpbuymail:sub_prolink1") === "sent", r);

  reset();
  r = await post(evt("checkout.session.completed", {
    id: "cs_dashbuy", object: "checkout.session", mode: "subscription", status: "complete", amount_total: 1999,
    customer_details: { email: "dash@clinic.org" }, subscription: "sub_dashbuy", metadata: { plan: "slp-pro", slp: "dash@clinic.org" },
  }));
  ok("a dashboard checkout, where the clinician was already signed in, sends no sign-in email",
    r.j.ignored === "signed-in" && MAILS.length === 0 && STRIPE.length === 0, r);

  ok("readLifetime ignores a subscription and an unpaid payment",
    readLifetime({ mode: "subscription", payment_status: "paid", payment_link: "plink_1UlFeaEg0RAWkp6ZTdItxVnH", id: "cs_x" }).kind === "no" &&
    readLifetime({ mode: "payment", payment_status: "unpaid", id: "cs_y", payment_intent: "pi_y", payment_link: "plink_1UlFeaEg0RAWkp6ZTdItxVnH" }).kind === "no");

  // The weekend /discount checkout: Sona Pro, coupon sona-pro-bf-2026, $9.99
  // for 3 months. Same login email as /plans, and the link signs the buyer
  // into the dashboard.
  const bfMeta = { plan: "slp-pro", slp: "Promo.Buyer@clinic.org", from: "plans", offer: "bf-2026" };
  reset();
  r = await post(evt("customer.subscription.created", proSub({ id: "sub_bf1", status: "active", metadata: bfMeta })));
  const bfMail = MAILS[0] || {};
  const bfTok = String(bfMail.text || "").match(/https:\/\/app\.speaksona\.com\/api\/slp\/auth\/verify\?token=([^\s]+)/);
  const bfToken = bfTok ? decodeURIComponent(bfTok[1]) : "";
  ok("a discounted Sona Pro start ($9.99 coupon, from /plans or /discount) emails one sign-in link",
    r.status === 200 && MAILS.length === 1 && JSON.stringify(bfMail.to) === JSON.stringify(["promo.buyer@clinic.org"]) &&
    /Sona Pro is on/.test(bfMail.subject || "") && /slp-login\.html/.test(bfMail.text || "") && !!bfToken &&
    K.get("slpbuymail:sub_bf1") === "sent" && !K.has("slpacct:promo.buyer@clinic.org"), r);
  r = await post(evt("checkout.session.completed", {
    id: "cs_bf1", object: "checkout.session", mode: "subscription", status: "complete", payment_status: "paid", amount_total: 999,
    customer_details: { email: "Promo.Buyer@clinic.org" }, subscription: "sub_bf1",
    metadata: bfMeta, discounts: [{ coupon: "sona-pro-bf-2026" }],
  }));
  ok("…the checkout session for that same subscription does not send a second email",
    r.status === 200 && MAILS.length === 1, r);

  const verify = loadTs(path.join(REPO, "app/api/slp/auth/verify/route.ts"));
  const verifyUrl = "https://app.speaksona.com/api/slp/auth/verify?token=" + encodeURIComponent(bfToken);
  const seen = await verify.GET(new NextRequest(verifyUrl));
  const seenHtml = await seen.text();
  ok("the link opens a sign-in button and does not use itself up",
    seen.status === 200 && /Sign in/.test(seenHtml) && [...K.keys()].some((k) => k.startsWith("slptok:")));
  const signed = await verify.POST(new NextRequest(verifyUrl, { method: "POST", headers: { origin: "https://app.speaksona.com" } }));
  let acct = null;
  try { acct = JSON.parse(K.get("slpacct:promo.buyer@clinic.org") || "null"); } catch { acct = null; }
  ok("pressing the button creates the account, sets the dashboard cookie, and opens the dashboard",
    signed.status === 303 && signed.headers.get("location") === "https://app.speaksona.com/slp.html?start=trial" &&
    /slp_session=/.test(signed.headers.get("set-cookie") || "") && acct && acct.email === "promo.buyer@clinic.org" && acct.terms === "pro-2026-11-12",
    { status: signed.status, location: signed.headers.get("location"), cookie: signed.headers.get("set-cookie"), acct });
  const spent = await verify.GET(new NextRequest(verifyUrl));
  ok("the same link does not sign anyone in twice; the sign-in page is where a fresh link is requested",
    spent.status === 302 && spent.headers.get("location") === "https://app.speaksona.com/slp-login.html?err=expired");
  const dash = readFileSync(path.join(REPO, "public/slp.html"), "utf8");
  ok("that dashboard address opens another checkout only while the dashboard is locked and a free trial is still offered",
    /start&&dashLocked\(\)&&proOffer\(\)&&proTrial\(\)/.test(dash));

  // The promo page may stamp the coupon and the email without from: plans.
  reset();
  r = await post(evt("checkout.session.completed", {
    id: "cs_disc1", object: "checkout.session", mode: "subscription", status: "complete", payment_status: "paid", amount_total: 999,
    customer_details: { email: "Weekend.Buyer@clinic.org" }, subscription: "sub_disc1",
    metadata: { plan: "slp-pro", slp: "Weekend.Buyer@clinic.org", offer: "bf-2026" },
    discounts: [{ coupon: { id: "sona-pro-bf-2026" } }],
  }));
  ok("a /discount checkout with the coupon and no from: plans still emails the dashboard sign-in, once",
    r.status === 200 && r.j.sent === true && MAILS.length === 1 && JSON.stringify(MAILS[0].to) === JSON.stringify(["weekend.buyer@clinic.org"]) &&
    /\/api\/slp\/auth\/verify\?token=/.test(MAILS[0].text || "") && K.get("slpbuymail:sub_disc1") === "sent", r);
  r = await post(evt("customer.subscription.created", proSub({
    id: "sub_disc1", status: "active",
    metadata: { plan: "slp-pro", slp: "weekend.buyer@clinic.org", offer: "bf-2026" },
    discount: { coupon: { id: "sona-pro-bf-2026", object: "coupon" } },
  })));
  ok("…and the subscription event for it does not send another", MAILS.length === 1 && r.status === 200, r);

  delete process.env.RESEND_API_KEY;
}

// Exercise the real signed Stripe endpoint through the same in-memory store as the
// public and dashboard routes. Nothing in these requests sends money or email.
{
  reset();
  const api = (file) => loadTs(path.join(REPO, file));
  const dashboard = api("app/api/slp/partners/route.ts");
  const parent = api("app/api/partners/route.ts");
  const founder = api("app/api/founders/partners/route.ts");
  const auth = api("lib/slpAuth.ts");
  const origin = "https://app.speaksona.com";
  const owner = "linda@school.org", buyer = "adult@example.com";
  const clinician = (email) => "slp_session=" + auth.signSession({ email, code:"", iat:Date.now(), exp:Date.now()+60000 });
  const ask = async (api, {body, cookie="", key="", search="", host=origin, ua=""}={}) => {
    const req = new NextRequest(origin + "/api/partners" + search, {
      method: body ? "POST" : "GET",
      headers: {cookie, origin:host, "user-agent":ua, "x-founder-key":key, "content-type":"application/json"},
      ...(body ? {body:JSON.stringify(body)} : {}),
    });
    const response = await api[req.method](req);
    const json = await response.json();
    return { ...json, status:response.status, cookie:(response.headers.get("set-cookie")||"").split(";")[0] };
  };
  Object.assign(process.env, {RESEND_API_KEY:"re_test_fake",FOUNDER_KEY:"test-key-123456",SONA_PARTNERS:"0",
    SLP_AUTH_SECRET:"fake-partner-test-secret", VERCEL_ENV:"production", STRIPE_SECRET_KEY:"sk_live_fixture"});
  const key = process.env.FOUNDER_KEY;
  const cookie = clinician(owner);
  const account = "slpacct:" + owner;
  K.set(account, JSON.stringify({email:owner, clinicianRole:"slpa", code:"code-a", familyKey:"never-return"}));
  const join = {cookie, body:{accept:true}};
  ok("partners are off by default", !(await ask(dashboard, join)).enabled && !(await ask(parent)).ok);
  process.env.SONA_PARTNERS="1";
  ok("only a signed-in browser can enroll", (await ask(dashboard)).status===401 &&
    !(await ask(dashboard,{...join,ua:"SonaSLPApp/1"})).ok && !(await ask(dashboard,{...join,host:"https://elsewhere.invalid"})).ok);
  ok("consent is explicit, no code on a read", !(await ask(dashboard,{cookie})).link && !(await ask(dashboard,{cookie,body:{}})).ok);
  const enrolled = await ask(dashboard, join);
  ok("SLPAs get a durable public post link with no credentials", enrolled.joined && enrolled.link === (await ask(dashboard,join)).link &&
    /^https:\/\/app\.speaksona\.com\/discover\.html\?via=[a-f0-9]{24}$/.test(enrolled.link) && !JSON.stringify(enrolled).includes("never-return"), enrolled);
  const via = new URL(enrolled.link).searchParams.get("via");
  const search = "?via=" + via;
  const page = await ask(parent,{search});
  const body = {via,publicPost:true,noClient:true};
  const begin = async (browser=page.cookie) => ask(parent,{cookie:browser,body});
  ok("link requires an enrolled creator, public discovery and no client connection", page.ok && page.cookie &&
    !(await ask(parent,{search:search+"&slp=private"})).ok && !(await ask(parent,{search:"?via=abcdefgh"})).ok &&
    !(await begin("")).ok && !(await begin(page.cookie+"; sona_care=1")).ok &&
    !(await ask(parent,{cookie:page.cookie,body:{...body,noClient:false}})).ok &&
    !(await ask(parent,{cookie:page.cookie,body:{...body,inv:"x"}})).ok && !(await ask(parent,{search,cookie})).ok);
  const ticket = async (browser) => {
    const out = await begin(browser);
    const url = new URL(out.url);
    const ref = url.searchParams.get("client_reference_id");
    ok("Stripe gets only an opaque one-time reference", url.origin==="https://buy.stripe.com" && /^sp_[0-9a-f]{32}$/.test(ref) && !url.href.includes(via));
    return ref;
  };
  const order = async (ref, email=buyer, browser) => ({
    id:"cs_"+ref, created:Math.floor(Date.now()/1000), object:"checkout.session", mode:"payment",payment_status:"paid",status:"complete",
    customer_details:{email},payment_intent:"pi_"+ref,payment_link:"plink_1UlFeaEg0RAWkp6ZTdItxVnH",
    amount_total:2700, currency:"usd", client_reference_id:await ticket(browser || (await ask(parent,{search})).cookie)
  });
  const buy = (o,live=true) => post(evt("checkout.session.completed",o,undefined,live));
  const summary = () => ask(dashboard,{cookie});
  const admin = () => ask(founder,{key});
  const act = (ref, action, extra={}) => ask(founder,{key,body:{ref:"pi_"+ref,action,checked:true,cents:1080,...extra}});
  const refund = (ref,n) => post(evt("charge.refunded",{payment_intent:"pi_"+ref,amount_refunded:n,refunded:n===2700,currency:"usd"}));
  const first = await order("first");
  const result = await buy(first);
  await post(evt("checkout.session.async_payment_succeeded",first));
  await buy({...first,id:"cs_reuse",payment_intent:"pi_reuse",customer_details:{email:"reuse@example.com"}});
  const totals = await summary();
  ok("signed paid lifetime sale once, no double credit or family disclosure", result.status===200 && totals.sales===1 && totals.pendingCents===1080 && totals.paidCents===0 &&
    !JSON.stringify(totals).includes("pi_first") && !JSON.stringify(totals).includes(buyer) && !JSON.stringify(await admin()).includes(buyer), totals);
  ok("only the founder reviews, approval needs a separate client check and payment follows approval",
    (await ask(founder)).status===401 && !(await act("first","paid")).ok && !(await act("first","approve",{checked:false})).ok &&
    (await act("first","approve")).ok && (await summary()).readyCents===1080 &&
    (await act("first","paid")).ok && !(await act("first","paid")).ok && (await summary()).paidCents===1080);
  await refund("first",2700);
  ok("a refund after payout is flagged for recovery", (await admin()).rows.some(r=>r.ref==="pi_first" && r.state==="recover"));
  const pending = await order("partial","new@example.org");
  await refund("partial",700);
  await buy(pending);
  await refund("partial",200);
  ok("out-of-order partial refunds can only reduce a commission", (await summary()).pendingCents===800);
  await refund("partial",2700);
  await buy(pending);
  ok("refund and replay cannot restore commission", !(await act("partial","approve")).ok && (await summary()).pendingCents===0);
  K.set("leads:all", [JSON.stringify({email:"CLIENT@EXAMPLE.ORG",source:"join",role:"parent"})]);
  await buy(await order("client","client@example.org"));
  await buy(await order("self",owner));
  await buy({...await order("invalid","arbitrary@example.org"),client_reference_id:via});
  await buy(await order("test","test@example.org"),false);
  await buy({...await order("other","other@example.org"),payment_link:"plink_other",metadata:{plan:"parent-lifetime"}});
  await buy({...await order("wrong","wrong@example.org"),currency:"eur"});
  await buy({...await order("unpaid","unpaid@example.org"),payment_status:"unpaid"});
  ok("clients, self, test payments, foreign currencies, wrong links, forged codes and unpaid sessions never earn", (await summary()).pendingCents===0);
  const later = await order("later","later@example.org");
  await buy(later);
  K.get("leads:all").push(JSON.stringify({source:"join",role:"parent",email:"later@example.org"}));
  ok("a clinician connection found at review prevents payout", !(await act("later","approve")).ok);
  const disputed = await order("disputed","disputed@example.org");
  await buy(disputed);
  await post(evt("charge.dispute.created",{payment_intent:"pi_disputed"}));
  ok("disputes block a sale", !(await act("disputed","approve")).ok);
  const item = async ref => (await admin()).rows.find(r => r.ref === "pi_"+ref);
  const taxed = async ref => ({...await order(ref,ref+"@example.org"), amount_total:2970, total_details:{amount_tax:270}});
  const taxRefund = (ref, n) => post(evt("charge.refunded", {
    amount:2970, payment_intent:"pi_"+ref, amount_refunded:n, refunded:n===2970, currency:"usd"
  }));
  const before = await taxed("taxbefore");
  await taxRefund("taxbefore",1485); // $13.50 plus $1.35 refunded before the checkout event
  await buy(before);
  await buy(before);
  await taxRefund("taxbefore",1485);
  await taxRefund("taxbefore",297);
  ok("half of a taxed lifetime purchase leaves half the commission even before checkout and on replay",
    (await item("taxbefore"))?.cents===540 && (await item("taxbefore"))?.state==="pending");
  await taxRefund("taxbefore",2970);
  ok("a full taxed refund eliminates the whole commission", (await item("taxbefore"))?.state==="excluded");
  const paid = await taxed("taxpaid");
  await buy(paid);
  ok("commission starts on the pre-tax amount", (await act("taxpaid","approve")).ok && (await act("taxpaid","paid")).ok);
  await taxRefund("taxpaid",594);
  const recover = (cents,priorRecovered) => act("taxpaid","recovered",{cents,priorRecovered});
  ok("return only the pre-tax share after a taxed refund", (await item("taxpaid"))?.cents===216);
  ok("record one recovery, retain net earnings, and reject a duplicate",
    (await recover(216,0)).ok && !(await recover(216,0)).ok &&
    (await summary()).paidCents===864 && (await item("taxpaid"))?.state==="recovered");
  await taxRefund("taxpaid",1188);
  await buy(paid);
  await taxRefund("taxpaid",594);
  ok("another equal refund requires a fresh review even when the amount matches",
    (await item("taxpaid"))?.state==="recover" && (await item("taxpaid"))?.cents===216 &&
    (await item("taxpaid"))?.recoveredCents===216 && !(await recover(216,0)).ok &&
    !(await recover(216,undefined)).ok && (await recover(216,216)).ok && (await summary()).paidCents===648);
  await post(evt("charge.dispute.created",{payment_intent:"pi_taxpaid"}));
  await taxRefund("taxpaid",1485);
  ok("a later dispute reopens the outstanding balance only", (await item("taxpaid"))?.state==="recover" &&
    (await item("taxpaid"))?.cents===648 && (await recover(648,432)).ok && (await summary()).paidCents===0);
  await taxRefund("taxpaid",2970);
  ok("replaying a full reversal does not reopen a settled balance",
    (await item("taxpaid"))?.state==="recovered" && !(await recover(648,432)).ok);
  await buy(await order("incremental","incremental@example.org"));
  await act("incremental","approve"); await act("incremental","paid");
  await refund("incremental",500);
  await act("incremental","recovered",{cents:200,priorRecovered:0});
  await refund("incremental",2700);
  ok("full refund after a previous partial recovery calls for the remaining commission only",
    (await item("incremental"))?.state==="recover" && (await item("incremental"))?.cents===880);
  const legacy = JSON.parse(K.get("partner:sale:pi_incremental"));
  delete legacy.recoveredCents;
  K.set("partner:sale:pi_incremental",JSON.stringify(legacy));
  ok("a timestamp-only recovery requires manual reconciliation, never a second collection",
    (await item("incremental"))?.state==="reconcile" && !(await act("incremental","recovered")).ok);
  const gone = await order("gone","gone@example.org");
  K.delete(account);
  await buy(gone);
  ok("closing an account kills old links without interfering with family access", !(await ask(parent,{search})).ok && !!K.get("parentlife:gone@example.org"));
}

// ── the source never logs an address or keeps money ──
{
  const src = readFileSync(path.join(REPO, "app/api/stripe/webhook/route.ts"), "utf8") + readFileSync(path.join(REPO, "lib/stripeHook.ts"), "utf8") +
    readFileSync(path.join(REPO, "lib/stripePurchase.ts"), "utf8") + readFileSync(path.join(REPO, "lib/parentWelcome.ts"), "utf8") +
    readFileSync(path.join(REPO, "app/api/family/welcome/route.ts"), "utf8");
  ok("no console line carries an email", !/console\.[a-z]+\([^)]*email/i.test(src));
  ok("the welcome never contains a password", !/password/i.test(readFileSync(path.join(REPO, "lib/parentWelcome.ts"), "utf8") + readFileSync(path.join(REPO, "app/api/family/welcome/route.ts"), "utf8")));
}

console.log(`\n${passes} passed, ${fails} failed`);
console.log(fails ? "FAILURES" : "ALL GREEN");
process.exit(fails ? 1 : 0);
