// Free therapist access and historical Stripe billing.
// Every verified account opens its own dashboard and covers its families.
// Keep sign-in, child and practice ownership, team privacy, one-use email
// links and ticket renewal intact. Old checkouts can still finish, and no
// remaining clinician endpoint can sell a plan or modify a subscription.
// The routes are TypeScript. Like familylogintest, this suite transpiles each
// module to CommonJS with the repo's own `typescript` and hands it a require
// that maps "@/x" to the repo file and "stripe" to a FAKE Stripe — so every
// route runs for real against a fake Stripe, a fake KV (behind the same
// fetch the real kvCmd makes) and a fake Resend, and the suite can read
// every command and every outbound call they made.
import { readFileSync, existsSync } from "node:fs";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import path from "node:path";

const require = createRequire(import.meta.url);
const ts = require("typescript");
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const { NextRequest } = require(path.join(ROOT, "node_modules/next/server"));

let fails = 0;
const ok = (n, p, extra) => { if (!p) fails++; console.log((p ? "PASS " : "FAIL ") + n + (p ? "" : "  → " + (extra || ""))); };
const read = (rel) => (existsSync(path.join(ROOT, rel)) ? readFileSync(path.join(ROOT, rel), "utf8") : "");
// A "must not appear" check reads CODE, not the comment that explains the ban.
const noComments = (src) => src
  .replace(/<!--[\s\S]*?-->/g, " ")
  .replace(/\/\*[\s\S]*?\*\//g, " ")
  .replace(/(^|[^:"'])\/\/[^\n]*/g, "$1");

// ── env: a store, a signing secret, Stripe and Resend all "configured" ──
const ENV_KEYS = ["KV_REST_API_URL", "KV_REST_API_TOKEN", "UPSTASH_REDIS_REST_URL", "UPSTASH_REDIS_REST_TOKEN", "SLP_AUTH_SECRET",
  "VERCEL_ENV", "STRIPE_SECRET_KEY", "STRIPE_PRICE_ID_SLP_CASELOAD", "STRIPE_PRICE_ID_SLP_CASELOAD_ADDON", "STRIPE_PRICE_ID_SLP_SELF", "STRIPE_PRICE_ID_SLP_PRO", "STRIPE_PRICE_ID_SLP_CLINIC", "STRIPE_PORTAL_CONFIG_CASELOAD", "RESEND_API_KEY", "FOUNDER_KEY", "KIT_API_KEY", "LEAD_WEBHOOK_URL", "NEXT_PUBLIC_SITE_URL"];
for (const k of ENV_KEYS) delete process.env[k];
const KV_URL = "https://kv.caseload.test.invalid";
process.env.KV_REST_API_URL = KV_URL;
process.env.KV_REST_API_TOKEN = "kv-test-token";
process.env.SLP_AUTH_SECRET = "caseload-test-secret";
process.env.STRIPE_SECRET_KEY = "sk_test_caseload";
process.env.RESEND_API_KEY = "re_test_caseload";
process.env.FOUNDER_KEY = "founder-key-for-tests";
// SONA CLINIC IS HIDDEN (18 Nov 2026, lib/caseload CLINIC_ON = false). The
// suite forces it on, as a developer's machine may, so every Clinic check
// below still plays the dormant code; "Sona Clinic hidden" near the end turns
// the force off and holds what a clinician meets while it ships switched off.
process.env.SONA_CLINIC_FORCE = "1";

// ── the fake store, spoken to through fetch exactly as kvCmd speaks ──
const KV = { K: new Map(), H: new Map(), TTL: new Map(), log: [], down: false };
const hash = (k) => { if (!KV.H.has(k)) KV.H.set(k, new Map()); return KV.H.get(k); };
function kvExec(cmd) {
  const c = cmd.map(String);
  const [op, key] = c;
  switch (op) {
    case "GET": return KV.K.has(key) ? KV.K.get(key) : null;
    case "SET": {
      const rest = c.slice(3);
      if (rest.includes("NX") && KV.K.has(key)) return null;
      KV.K.set(key, c[2]);
      const ex = rest.indexOf("EX"); if (ex >= 0) KV.TTL.set(key, Number(rest[ex + 1])); else KV.TTL.delete(key);
      return "OK";
    }
    case "GETDEL": { const v = KV.K.has(key) ? KV.K.get(key) : null; KV.K.delete(key); return v; }
    case "INCR": { const n = Number(KV.K.get(key) || 0) + 1; KV.K.set(key, String(n)); return n; }
    case "EVAL": {
      if (c[1].startsWith("-- slpbuymail:release\n")) {
        return KV.K.get(c[3]) === c[4] ? kvExec(["DEL", c[3]]) : 0;
      }
      if (c[1].startsWith("-- slpacct:update\n")) {
        return KV.K.get(c[3]) === c[4] ? kvExec(["SET", c[3], c[5]]) : null;
      }
      // lib/rateLimit.ts: INCR and, when the bucket has none, its time limit, in one call.
      if (!/^-- rl:incr\n/.test(c[1])) throw new Error("fake kv does not speak this script");
      const k = c[3], n = Number(KV.K.get(k) || 0) + 1; KV.K.set(k, String(n));
      if (!KV.TTL.has(k)) KV.TTL.set(k, Number(c[4]));
      return n;
    }
    case "EXPIRE": KV.TTL.set(key, Number(c[2])); return 1;
    case "DEL": return (KV.K.delete(key) ? 1 : 0) + (KV.H.delete(key) ? 1 : 0);
    case "MGET": return c.slice(1).map((k) => (KV.K.has(k) ? KV.K.get(k) : null));
    case "HSET": { let added = 0; for (let i = 2; i + 1 < c.length; i += 2) { if (!hash(key).has(c[i])) added++; hash(key).set(c[i], c[i + 1]); } return added; }
    case "HSETNX": { if (hash(key).has(c[2])) return 0; hash(key).set(c[2], c[3]); return 1; }
    case "HGET": return KV.H.has(key) && KV.H.get(key).has(c[2]) ? KV.H.get(key).get(c[2]) : null;
    case "HGETALL": return KV.H.has(key) ? [...KV.H.get(key)].flat() : [];
    case "HDEL": { let n = 0; for (const f of c.slice(2)) if (KV.H.has(key) && KV.H.get(key).delete(f)) n++; return n; }
    case "HEXISTS": return KV.H.has(key) && KV.H.get(key).has(c[2]) ? 1 : 0;
    case "HLEN": return KV.H.has(key) ? KV.H.get(key).size : 0;
    case "SCAN": {
      const pat = c[c.indexOf("MATCH") + 1] || "*";
      const re = new RegExp("^" + pat.replace(/[.+?^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*") + "$");
      return ["0", [...KV.K.keys()].filter((k) => re.test(k))];
    }
    case "LRANGE": return [];
    default: throw new Error("fake kv does not speak " + op);
  }
}

// ── every other outbound call: Resend is faked, everything else recorded ──
const OUT = [];
const RESEND = { sent: [], status: 200, body: "{}" };
globalThis.fetch = async (url, init) => {
  const u = String(url);
  if (u === KV_URL) {
    const cmd = JSON.parse(init.body);
    KV.log.push(cmd.map(String));
    if (KV.down) return new Response("{}", { status: 503 });
    return Response.json({ result: kvExec(cmd) });
  }
  const body = init && init.body ? (() => { try { return JSON.parse(init.body); } catch { return init.body; } })() : null;
  OUT.push({ url: u, body });
  if (u === "https://api.resend.com/emails") {
    RESEND.sent.push(body);
    return new Response(RESEND.body, { status: RESEND.status });
  }
  if (u.endsWith("/api/lead")) return Response.json({ ok: true, captured: true });
  return new Response("{}", { status: 404 });
};

// ── the fake Stripe: every `new Stripe(key)` in a route gets this client ──
const S = { calls: [], down: false, searchDown: false, subs: new Map(), sessions: new Map(), customers: [], searchNoise: [], cfgFail: false, badCfg: new Set(), coupons: new Map() };
let csSeq = 0, cfgSeq = 0;
const stripeErr = (msg, code) => Object.assign(new Error(msg), { code });
const need = () => { if (S.down) throw new Error("stripe is down (test)"); };
const client = {
  prices: { retrieve: async (id) => {
    S.calls.push(["prices.retrieve", id]); need();
    if (id !== "price_annual123") throw stripeErr("No such price", "resource_missing");
    return { id, active: true, unit_amount: 14999, currency: "usd", type: "recurring", billing_scheme: "per_unit", product: "prod_annual123", recurring: { interval: "year", interval_count: 1, usage_type: "licensed" } };
  } },
  checkout: { sessions: {
    create: async (p) => { S.calls.push(["checkout.sessions.create", p]); need(); const id = "cs_test_" + String(++csSeq).padStart(14, "0"); return { id, url: "https://checkout.stripe.test/c/" + id }; },
    retrieve: async (id, opts) => {
      S.calls.push(["checkout.sessions.retrieve", id, opts]); need();
      const s = S.sessions.get(id); if (!s) throw stripeErr("No such checkout.session", "resource_missing");
      const out = { ...s };
      if (opts && opts.expand && opts.expand.includes("subscription") && typeof s.subscription === "string") out.subscription = S.subs.get(s.subscription) || s.subscription;
      return out;
    },
  } },
  subscriptions: {
    retrieve: async (id) => { S.calls.push(["subscriptions.retrieve", id]); need(); const s = S.subs.get(id); if (!s) throw stripeErr("No such subscription", "resource_missing"); return s; },
    // Stripe merges metadata keys on update.
    update: async (id, p) => {
      S.calls.push(["subscriptions.update", id, p]); need(); const s = S.subs.get(id); if (!s) throw stripeErr("No such subscription", "resource_missing");
      if (p && p.metadata) s.metadata = { ...(s.metadata || {}), ...p.metadata };
      return s;
    },
    search: async ({ query }) => {
      S.calls.push(["subscriptions.search", query]); need();
      const m = /metadata\['slp'\]:'([^']*)'/.exec(query);
      const hits = [...S.subs.values()].filter((s) => m && s.metadata && s.metadata.slp === m[1]);
      return { data: [...hits, ...S.searchNoise], has_more: false, next_page: null };
    },
    list: async ({ customer }) => { S.calls.push(["subscriptions.list", customer]); need(); return { data: [...S.subs.values()].filter((s) => s.customer === customer) }; },
  },
  customers: {
    list: async ({ email }) => { S.calls.push(["customers.list", email]); need(); return { data: S.customers.filter((c) => c.email === email) }; },
    // Payment-link restore looks up metadata paid_by when the typed address is not the customer's own.
    search: async ({ query }) => {
      S.calls.push(["customers.search", query]);
      if (S.searchDown) throw new Error("customer search is down (test)");
      need();
      const paid = /metadata\['paid_by'\]:'((?:\\'|[^'])*)'/.exec(query);
      const who = paid ? paid[1].replace(/\\'/g, "'").replace(/\\\\/g, "\\").toLowerCase() : "";
      const lifetime = /metadata\['access'\]:'lifetime'/.test(query);
      return { data: S.customers.filter((c) => lifetime && c.metadata && String(c.metadata.access || "").toLowerCase() === "lifetime" && String(c.metadata.paid_by || "").toLowerCase() === who) };
    },
  },
  // Black Friday (BF1): Stripe's coupons, as Stripe answers about them.
  coupons: {
    retrieve: async (id) => { S.calls.push(["coupons.retrieve", id]); need(); const c = S.coupons.get(id); if (!c) throw stripeErr("No such coupon: '" + id + "'", "resource_missing"); return c; },
    create: async (p) => {
      S.calls.push(["coupons.create", p]); need();
      // Stripe's own limit (25 Nov 2026: a 41-character name sent every Black Friday checkout to the trial)
      if (p.name && p.name.length > 40) throw stripeErr("Invalid string: " + p.name + "; must be at most 40 characters", "parameter_invalid_string_too_long");
      if (S.coupons.has(p.id)) throw stripeErr("Coupon already exists.", "resource_already_exists");
      const c = { object: "coupon", valid: true, ...p }; S.coupons.set(p.id, c); return c;
    },
  },
  billingPortal: {
    sessions: { create: async (p) => {
      S.calls.push(["billingPortal.sessions.create", p]); need();
      // a configuration Stripe no longer knows (deleted, or the other mode's) is refused on its `param`, as Stripe does
      if (p.configuration && S.badCfg.has(p.configuration)) throw Object.assign(new Error("No such configuration: '" + p.configuration + "'"), { code: "resource_missing", param: "configuration" });
      return { url: "https://billing.stripe.test/p/" + p.customer + (p.configuration ? "?cfg=" + p.configuration : "") };
    } },
    configurations: { create: async (p) => {
      S.calls.push(["billingPortal.configurations.create", p]); need();
      if (S.cfgFail) throw new Error("portal configuration refused (test)");
      return { id: "bpc_test_" + String(++cfgSeq).padStart(6, "0"), ...p };
    } },
  },
};
function FakeStripe() { return client; }
const nowS = () => Math.floor(Date.now() / 1000);
function mkSub(id, o = {}) {
  const metadata = {};
  if (o.plan !== null) metadata.plan = o.plan === undefined ? "slp-caseload" : o.plan;
  if (o.slp) metadata.slp = o.slp;
  if (o.tier) metadata.tier = o.tier;
  if (o.addon) metadata.addon = "1";
  const s = {
    id, status: o.status || "active", customer: o.customer || "cus_" + id, metadata,
    cancel_at_period_end: !!o.cancel, cancel_at: null,
    items: { data: [{ current_period_end: o.periodEnd === undefined ? nowS() + 300 * 86400 : o.periodEnd, price: { unit_amount: 7999, recurring: { interval: o.interval || "year" } } }] },
  };
  S.subs.set(id, s);
  return s;
}

// ── the loader: TS → CJS, "@/x" → the repo, "stripe" → the fake ──
const cache = new Map();
function loadTs(file) {
  if (cache.has(file)) return cache.get(file).exports;
  const mod = { exports: {} }; cache.set(file, mod);
  const js = ts.transpileModule(readFileSync(file, "utf8"), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true } }).outputText;
  const req = (s) => s === "stripe" ? FakeStripe
    : s.startsWith("@/") ? loadTs(path.join(ROOT, s.slice(2) + (s.endsWith(".ts") ? "" : ".ts")))
    : s === "next/server" ? require(path.join(ROOT, "node_modules/next/server"))
    : require(s);
  new Function("require", "module", "exports", js)(req, mod, mod.exports);
  return mod.exports;
}
const L = (rel) => loadTs(path.join(ROOT, rel));

let A, C, W, F, CH, R = {};
try {
  A = L("lib/slpAuth.ts");
  C = L("lib/caseload.ts");
  W = L("lib/workEmail.ts");
  F = L("lib/founder.ts");
  CH = L("lib/charter.ts");
  for (const [k, rel] of Object.entries({
    plan: "app/api/slp/plan/route.ts", portal: "app/api/slp/plan/portal/route.ts", covered: "app/api/slp/covered/route.ts",
    self: "app/api/slp/self/route.ts", approve: "app/api/founders/approve/route.ts", redeem: "app/api/slp/redeem/route.ts",
    invite: "app/api/slp/invite/route.ts", request: "app/api/slp/auth/request/route.ts", verify: "app/api/slp/auth/verify/route.ts",
    account: "app/api/slp/account/route.ts", subscription: "app/api/subscription/route.ts", session: "app/api/checkout/session/route.ts",
    famPortal: "app/api/portal/route.ts", team: "app/api/slp/team/route.ts", teamAccept: "app/api/slp/team/accept/route.ts",
    roster: "app/api/slp/route.ts", child: "app/api/slp/child/route.ts", homework: "app/api/slp/homework/route.ts",
    play: "app/api/slp/play/route.ts", buy: "app/api/slp/checkout/route.ts", buyDone: "app/api/slp/checkout/done/route.ts",
    buyOld: "app/api/slp/buy/route.ts",
  })) R[k] = L(rel);
} catch (e) {
  console.log("(could not load the modules: " + (e && e.stack) + ")");
}
ok("every caseload module and route loads", !!(A && C && W && F && CH && R.plan && R.covered && R.self && R.approve), Object.keys(R).join());
if (!C) { console.log(fails + " FAILURES"); process.exit(1); }

// ── request helper ──
let ip = 0;
const cookieFor = (email) => "slp_session=" + encodeURIComponent(A.signSession({ email, code: "", iat: Date.now(), exp: Date.now() + 600000 }));
async function call(route, method, url, o = {}) {
  ip++;
  const requestUrl = new URL(url, "https://sona.test.invalid");
  const h = new Headers({ "content-type": "application/json", "x-real-ip": "10.9." + ((ip >> 8) & 255) + "." + (ip & 255), origin: requestUrl.origin, ...(o.headers || {}) });
  if (o.as) h.set("cookie", cookieFor(o.as));
  const init = { method, headers: h };
  if (o.body !== undefined) init.body = typeof o.body === "string" ? o.body : JSON.stringify(o.body);
  const res = await route[method](new NextRequest(requestUrl, init));
  let json = null; try { json = await res.clone().json(); } catch { json = null; }
  let text = ""; try { text = await res.clone().text(); } catch { text = ""; }
  return { status: res.status, json, text, location: res.headers.get("location"), cookie: res.headers.get("set-cookie"), headers: res.headers };
}
// console.error, captured: the suite stays readable, and can prove what was never logged
const ERRS = [];
const realErr = console.error;
console.error = (...a) => { ERRS.push(a.map(String).join(" ")); };

const iso = () => new Date().toISOString();
function seedAcct(email, o = {}) {
  const a = { email, name: o.name === undefined ? "Sam Rivera" : o.name, clinic: "", code: o.code || "", familyKey: o.familyKey || "", createdAt: iso() };
  // a NEW-era account (from 29 Sep 2026) unless told otherwise: `terms: false`
  // is before 24 Sep, and a string is that stamp (C.FREE_SELF_TERMS: 24–29 Sep)
  if (o.terms !== false) a.terms = typeof o.terms === "string" ? o.terms : C.CASELOAD_TERMS;
  KV.K.set("slpacct:" + email, JSON.stringify(a));
  if (o.code) KV.K.set("slpcode:" + o.code, email);
  return a;
}
const storedPlan = (email) => { try { return JSON.parse(KV.K.get("slpplan:" + email)); } catch { return null; } };
const storedSelf = (email) => { try { return JSON.parse(KV.K.get("slpplan-self:" + email)); } catch { return null; } };
const storedPro = (email) => { try { return JSON.parse(KV.K.get("slpplan-pro:" + email)); } catch { return null; } };
const EARLY = { terms: "caseload-2026-09" };   // a 24–29 Sep account: own Premium free with a work email
const count = (pred) => S.calls.filter(pred).length;

// ═════════════════════════ constants and the work-email rule ═════════════════════════
{
  ok("each plan is $59.99 a year: 5999 cents, printed \"$59.99\" — for you, and for your caseload on top",
    C.SELF_CENTS === 5999 && C.SELF_PRICE === "$59.99" && C.CASELOAD_CENTS === 5999 && C.CASELOAD_PRICE === "$59.99");
  ok("…said per month as \"under $5 a month\" ($4.99 would imply $59.88), both as $119.98, \"under $10 a month\"",
    C.SELF_PER_MONTH === "under $5 a month" && C.CASELOAD_PER_MONTH === "under $5 a month" && C.CASELOAD_CENTS / 12 < 500 && C.SELF_CENTS / 12 < 500 &&
    C.BOTH_PRICE === "$" + ((C.SELF_CENTS + C.CASELOAD_CENTS) / 100).toFixed(2) && C.BOTH_PER_MONTH === "under $10 a month" && (C.SELF_CENTS + C.CASELOAD_CENTS) / 12 < 1000 &&
    !/4\.99 a month|\$5\.00|9\.99 a month|\$10\.00/.test(noComments(read("lib/caseload.ts"))));
  ok("the Stripe stamps, the terms stamps and the names are the contract's",
    C.CASELOAD_PLAN === "slp-caseload" && C.SELF_PLAN === "slp-self" && C.CASELOAD_ADDON === "1" &&
    C.CASELOAD_TERMS === "premium-2026-09-29" && C.FREE_SELF_TERMS === "caseload-2026-09" && C.LEGACY_CASELOAD_PRICE === "$79.99" &&
    C.CASELOAD_NAME === "Sona Premium for your caseload" && C.SELF_NAME === "Sona Premium for you");
  ok("Sona Pro is $19.99 a month (1999 cents), 14 days free, stamped slp-pro, named \"Sona Pro\", accounts from 12 Nov stamped pro-2026-11-12",
    C.PRO_CENTS === 1999 && C.PRO_PRICE === "$19.99" && C.PRO_PER === "a month" && C.PRO_INTERVAL === "month" && C.PRO_TRIAL_DAYS === 14 &&
    C.PRO_PLAN === "slp-pro" && C.PRO_NAME === "Sona Pro" && C.PRO_TERMS === "pro-2026-11-12");
  ok("…and \"$19.99\" is 1999 cents, never rounded to $20 anywhere in the library", C.PRO_PRICE === "$" + (C.PRO_CENTS / 100).toFixed(2) && !/\$20\b/.test(noComments(read("lib/caseload.ts"))));
  // SONA CLINIC (Travis, 17 Nov 2026): $99 a month for the practice, the
  // same 14 days free, 25 clinicians with the owner, stamped slp-clinic.
  ok("Sona Clinic is $99 a month (9900 cents), 14 days free like Sona Pro, stamped slp-clinic, named \"Sona Clinic\", 25 seats",
    C.CLINIC_CENTS === 9900 && C.CLINIC_PRICE === "$99" && C.CLINIC_PER === "a month" && C.CLINIC_INTERVAL === "month" &&
    C.CLINIC_TRIAL_DAYS === C.PRO_TRIAL_DAYS && C.CLINIC_TRIAL_DAYS === 14 && C.CLINIC_PLAN === "slp-clinic" && C.CLINIC_NAME === "Sona Clinic" && C.CLINIC_SEATS === 25);
  ok("…\"$99\" is 9900 cents exactly, and never \"$99.00\", \"$100\" or a per-clinician figure in the library",
    C.CLINIC_PRICE === "$" + C.CLINIC_CENTS / 100 && !/\$99\.00|\$100\b|\$3\.96|per clinician/i.test(noComments(read("lib/caseload.ts"))));
  ok("new accounts have their own free terms stamp", C.FREE_THERAPIST_TERMS === "free-2026-12-18");
  ok("a covered code has no cap: the old 300 is gone from the library", !("COVERED_REDEEM_CAP" in C));
  ok("covered statuses are active, trialing and past_due — and only those",
    [...C.COVERED_STATUSES].sort().join() === "active,past_due,trialing");

  const blocked = ["amy@gmail.com", "AMY@GMAIL.COM", "a@googlemail.com", "a@yahoo.com", "a@yahoo.co.uk", "a@ymail.com", "a@rocketmail.com",
    "a@hotmail.com", "a@hotmail.fr", "a@outlook.com", "a@outlook.com.au", "a@live.com", "a@live.ca", "a@msn.com", "a@icloud.com", "a@me.com",
    "a@mac.com", "a@aol.com", "a@proton.me", "a@protonmail.com", "a@pm.me", "a@gmx.de", "a@gmx.net", "a@mail.com", "a@zoho.com",
    "a@yandex.ru", "a@hey.com", "a@fastmail.com", "a@comcast.net", "a@att.net", "a@sbcglobal.net", "a@verizon.net", "a@cox.net",
    "a@charter.net", "a@bellsouth.net", "a@earthlink.net", "a@frontier.com", "a@optonline.net", "a@gmail.com."];
  const wrongly = blocked.filter((e) => W.isWorkEmail(e));
  ok("every free-mail inbox on the list is refused, in any case and any country domain", wrongly.length === 0, wrongly.join(" "));
  const work = ["sam@riverside-schools.org", "sam@district.k12.ca.us", "sam@childrens.hospital.org", "sam@brightspeech.com", "sam@live.district.k12.ca.us", "sam@uw.edu"];
  const refused = work.filter((e) => !W.isWorkEmail(e));
  ok("an employer's domain passes — including one that merely contains a brand word", refused.length === 0, refused.join(" "));
  ok("a malformed address is never a work address", !W.isWorkEmail("") && !W.isWorkEmail("nobody") && !W.isWorkEmail("@clinic.org") && !W.isWorkEmail("a@clinic"));
  ok("the block list is exported as a Set", W.CONSUMER_MAIL_DOMAINS instanceof Set && W.CONSUMER_MAIL_DOMAINS.has("gmail.com"));
}

// Historical billing status remains distinct from dashboard or family access.
{
  const kv = async (cmd) => kvExec(cmd);
  seedAcct("old@clinic.org", { terms: false });
  S.calls.length = 0;
  let st = await C.planStatus("old@clinic.org", { kv, stripe: client });
  ok("an account WITHOUT `terms` is grandfathered: covered, forever, free", st.active && st.source === "grandfathered" && st.periodEnd === null, JSON.stringify(st));
  ok("…decided without asking Stripe anything", S.calls.length === 0, JSON.stringify(S.calls));
  ok("grandfathered() is structural: a missing account is not, an account with `terms` is not",
    C.grandfathered({ email: "x" }) && !C.grandfathered(null) && !C.grandfathered({ terms: C.CASELOAD_TERMS }) && !C.grandfathered({ terms: "" }));

  seedAcct("new@clinic.org");
  st = await C.planStatus("new@clinic.org", { kv, stripe: client });
  ok("no legacy subscription appears on an unpaid account", !st.active && st.source === "none", JSON.stringify(st));
  const neg = storedPlan("new@clinic.org");
  // 24 Sep 2026: this pin read "cached with an expiry, so the next ten
  // minutes cost no Stripe search". Ten minutes of a remembered "no plan" was
  // ten minutes in which a clinician who had just paid (success redirect
  // lost) had every joining family told "not covered" — an answer the device
  // then keeps for six hours. A negative now lives a minute, in the store's
  // expiry AND in the freshness rule, so a lost redirect is found by the
  // next question after it.
  ok("…and the negative answer is cached for ONE MINUTE (store expiry 60s), not the ten a real mirror gets",
    neg && neg.sub === "" && neg.status === "none" && KV.TTL.get("slpplan:new@clinic.org") === 60 && C.NEGATIVE_MS === 60000, JSON.stringify(neg) + " ttl " + KV.TTL.get("slpplan:new@clinic.org"));
  S.calls.length = 0;
  await C.planStatus("new@clinic.org", { kv, stripe: client });
  ok("…inside that minute a second question costs no Stripe search", count((c) => c[0] === "subscriptions.search") === 0, JSON.stringify(S.calls));
  KV.K.set("slpplan:new@clinic.org", JSON.stringify({ ...neg, checkedAt: Date.now() - 61 * 1000 }));
  mkSub("sub_newlate", { slp: "new@clinic.org" });
  st = await C.planStatus("new@clinic.org", { kv, stripe: client });
  ok("…and past it, Stripe is asked again — a plan bought since is found, though ten minutes have not passed",
    st.active && st.source === "paid" && count((c) => c[0] === "subscriptions.search") === 1, JSON.stringify(st));
  S.subs.delete("sub_newlate"); KV.K.delete("slpplan:new@clinic.org");

  const t0 = Date.now();
  const cases = [["active", true], ["trialing", true], ["past_due", true], ["canceled", false], ["unpaid", false], ["incomplete", false], ["incomplete_expired", false], ["paused", false]];
  const wrong = cases.filter(([status, want]) =>
    C.recordActive({ sub: "s", customer: "c", status, periodEnd: nowS() + 1000, cancelAtPeriodEnd: false, checkedAt: t0 }) !== want);
  ok("a paid plan covers while Stripe says active, trialing or past_due (card-retry grace) — nothing else", wrong.length === 0, JSON.stringify(wrong));
  ok("a cancelled-at-period-end plan covers until the paid year ends",
    C.recordActive({ sub: "s", customer: "c", status: "active", periodEnd: nowS() + 86400, cancelAtPeriodEnd: true, checkedAt: t0 }));
  ok("…and not after — even while Stripe cannot be asked to confirm it",
    !C.recordActive({ sub: "s", customer: "c", status: "active", periodEnd: nowS() - 60, cancelAtPeriodEnd: true, checkedAt: t0 }));

  seedAcct("paid@clinic.org");
  mkSub("sub_paidlib", { slp: "paid@clinic.org" });
  KV.K.set("slpplan:paid@clinic.org", JSON.stringify({ sub: "sub_paidlib", customer: "cus_sub_paidlib", status: "active", periodEnd: nowS() + 86400, cancelAtPeriodEnd: false, checkedAt: Date.now() }));
  ok("covered(email) is true for a paid, live plan", (await C.covered("paid@clinic.org", { kv, stripe: client })) === true);

  // DON'T PAY TWICE (18 Nov 2026, review): once Sona Pro is on, planStatus
  // answers with it and hides the yearly plan still renewing beside it;
  // alsoRenews says so, for the dashboard's Settings to tell them to cancel.
  {
    const live = { active: true, status: "active", trialEnd: null, periodEnd: nowS() + 86400, cancelAtPeriodEnd: false, trialAvailable: false };
    const noClinic = { role: null, owner: "", active: false, status: "none", trialEnd: null, periodEnd: null, cancelAtPeriodEnd: false };
    const owner = { ...noClinic, role: "owner", owner: "paid@clinic.org", active: true, status: "active" };
    const o = (pro, clinic) => ({ kv, stripe: client, pro, clinic });
    ok("alsoRenews: Sona Pro on beside a live yearly plan is \"yearly\"", (await C.alsoRenews("paid@clinic.org", o(live, noClinic))) === "yearly");
    ok("…nothing on (no Pro, no Clinic) is null, without a search", (await C.alsoRenews("paid@clinic.org", o({ ...live, active: false }, noClinic))) === null);
    KV.K.set("slpplan:paid@clinic.org", JSON.stringify({ sub: "sub_paidlib", customer: "cus_sub_paidlib", status: "active", periodEnd: nowS() + 86400, cancelAtPeriodEnd: true, checkedAt: Date.now() }));
    ok("…a yearly plan already set to end is not counted", (await C.alsoRenews("paid@clinic.org", o(live, noClinic))) === null);
    ok("…an owned Sona Clinic with Sona Pro still renewing is \"pro\"", (await C.alsoRenews("paid@clinic.org", o(live, owner))) === "pro");
    ok("…and Pro set to end beside it is null", (await C.alsoRenews("paid@clinic.org", o({ ...live, cancelAtPeriodEnd: true }, owner))) === null);
    KV.K.set("slpplan:paid@clinic.org", JSON.stringify({ sub: "sub_paidlib", customer: "cus_sub_paidlib", status: "active", periodEnd: nowS() + 86400, cancelAtPeriodEnd: false, checkedAt: Date.now() }));
    seedAcct("proera@clinic.org", { terms: C.PRO_TERMS });
    KV.K.set("slpplan:proera@clinic.org", JSON.stringify({ sub: "sub_x", customer: "cus_x", status: "active", periodEnd: nowS() + 86400, cancelAtPeriodEnd: false, checkedAt: Date.now() }));
    ok("…a Pro-era account (never sold a yearly plan) is never \"yearly\"", (await C.alsoRenews("proera@clinic.org", o(live, noClinic))) === null);
    KV.K.delete("slpplan:proera@clinic.org");
  }

  KV.down = true;
  let threw = null;
  try { await C.planStatus("old@clinic.org", { kv: async (c) => { KV.log.push(c); return undefined; } }); } catch (e) { threw = e; }
  KV.down = false;
  ok("a store that does not answer is a THROW (StoreUnavailable), never \"not covered\"", threw instanceof C.StoreUnavailable, String(threw));
}

// ═════════════════════════ the clinician's OWN Premium (the library, 29 Sep 2026) ═════════════════════════
{
  const kv = async (cmd) => kvExec(cmd);
  const self = (email) => C.selfStatus(email, { kv, stripe: client });
  S.calls.length = 0;
  let st = await self("old@clinic.org");
  ok("before 24 Sep (no terms): their own Premium is on, free — \"for you and every kid on your caseload\"",
    st.active && st.source === "grandfathered" && !st.canRequest && count((c) => c[0].startsWith("subscriptions.")) === 0, JSON.stringify(st));

  seedAcct("early@riverside-schools.org", EARLY);
  S.calls.length = 0;
  st = await self("early@riverside-schools.org");
  ok("24–29 Sep with a work email: on, free, as they were told — and no Stripe call", st.active && st.source === "work-email" && !st.canRequest && S.calls.length === 0, JSON.stringify(st));
  seedAcct("early@gmail.com", EARLY);
  st = await self("early@gmail.com");
  ok("24–29 Sep on a free-mail address: off, and may still ask to be approved", !st.active && st.source === "none" && st.canRequest === true && st.workEmail === false, JSON.stringify(st));
  await C.setApproved("early@gmail.com", true, kv);
  st = await self("early@gmail.com");
  ok("…and once approved, on, free", st.active && st.source === "work-email", JSON.stringify(st));

  seedAcct("fresh@riverside-schools.org");
  st = await self("fresh@riverside-schools.org");
  ok("from 29 Sep a work email alone is NOT enough: off, and no request to make — it is bought", !st.active && st.source === "none" && st.canRequest === false && st.workEmail === true, JSON.stringify(st));
  await C.setApproved("fresh@riverside-schools.org", true, kv);
  st = await self("fresh@riverside-schools.org");
  ok("…nor does an approval switch it on for a new account", !st.active, JSON.stringify(st));
  KV.H.delete("slpaccess:fresh@riverside-schools.org");
  KV.K.delete("slpplan-self:fresh@riverside-schools.org"); KV.K.delete("slpplan:fresh@riverside-schools.org");

  const end = nowS() + 200 * 86400;
  mkSub("sub_selflib", { slp: "fresh@riverside-schools.org", plan: "slp-self", periodEnd: end, cancel: true });
  st = await self("fresh@riverside-schools.org");
  ok("a live slp-self subscription switches it on — with its end date, and set to end", st.active && st.source === "paid" && st.periodEnd === end && st.cancelAtPeriodEnd === true, JSON.stringify(st));
  ok("…mirrored under slpplan-self:<email>, never slpplan:", (storedSelf("fresh@riverside-schools.org") || {}).sub === "sub_selflib" && (storedPlan("fresh@riverside-schools.org") || {}).sub !== "sub_selflib", JSON.stringify(storedSelf("fresh@riverside-schools.org")));
  ok("the family is covered independently of a legacy own-phone plan", await C.covered("fresh@riverside-schools.org", { kv, stripe: client }));
  S.subs.delete("sub_selflib");

  seedAcct("addon@riverside-schools.org");
  mkSub("sub_addonlib", { slp: "addon@riverside-schools.org", addon: true });
  ok("a caseload ADD-ON (addon:\"1\") covers the caseload…", (await C.covered("addon@riverside-schools.org", { kv, stripe: client })) === true);
  st = await self("addon@riverside-schools.org");
  ok("…but not the clinician's own phone: that is the $59.99 it is added to", !st.active && st.source === "none", JSON.stringify(st));
  ok("…and the mirror remembers it was an add-on", (storedPlan("addon@riverside-schools.org") || {}).addon === true, JSON.stringify(storedPlan("addon@riverside-schools.org")));

  seedAcct("legacy@riverside-schools.org");
  mkSub("sub_legacylib", { slp: "legacy@riverside-schools.org" });
  st = await self("legacy@riverside-schools.org");
  ok("a caseload plan sold before 29 Sep (no addon stamp, the $79.99) still switches on the clinician's own phone",
    st.active && st.source === "caseload" && (storedPlan("legacy@riverside-schools.org") || {}).addon === false, JSON.stringify(st));
  KV.K.set("slpplan:legacy@riverside-schools.org", JSON.stringify({ sub: "sub_legacylib", customer: "cus_sub_legacylib", status: "active", periodEnd: nowS() + 86400, cancelAtPeriodEnd: false, checkedAt: Date.now() }));
  st = await self("legacy@riverside-schools.org");
  ok("…and so does a mirror written before this build, which has no addon field at all", st.active && st.source === "caseload", JSON.stringify(st));

  ok("isClinicianPlan knows all four clinician plans (Sona Clinic since 17 Nov 2026), and nothing else",
    C.isClinicianPlan({ plan: "slp-caseload" }) && C.isClinicianPlan({ plan: "slp-self" }) && C.isClinicianPlan({ plan: "slp-pro" }) && C.isClinicianPlan({ plan: "slp-clinic" }) &&
    !C.isClinicianPlan({ tier: "charter" }) && !C.isClinicianPlan({ plan: "annual" }) && !C.isClinicianPlan(null));
}

// Every real clinician account has the same access. Billing is historical only.
{
  const kv = async (cmd) => kvExec(cmd);
  S.calls.length = 0;
  const eras = [false, C.FREE_SELF_TERMS, C.CASELOAD_TERMS, C.PRO_TERMS, C.FREE_DASHBOARD_TERMS, C.FREE_THERAPIST_TERMS];
  for (const [i, terms] of eras.entries()) {
    const email = "era" + i + "@riverside-schools.org";
    const account = seedAcct(email, { terms });
    const opts = { kv, stripe: client };
    ok("dashboard and linked families free for " + (terms || "early account"),
      await C.dashboardOpen(email, opts) && await C.covered(email, opts) &&
      JSON.stringify(account) === KV.K.get("slpacct:" + email));
  }
  ok("no plan, subscription or trial lookup for access", S.calls.length === 0, JSON.stringify(S.calls));
  ok("an address without an account grants nothing", !await C.dashboardOpen("missing@test.invalid", { kv }) &&
    !await C.covered("missing@test.invalid", { kv }));
  seedAcct("gf@clinic.org", { terms: false, code: "gf-k4", familyKey: "GFKEY234" });
  seedAcct("buyer@riverside-schools.org", { ...EARLY, code: "buyer-k4", familyKey: "BUYKEY23" });
  seedAcct("racer@riverside-schools.org", { terms: C.PRO_TERMS, code: "racer-k4", familyKey: "RACEKEY2" });
  mkSub("sub_racer", { slp: "racer@riverside-schools.org", plan: "slp-pro", status: "trialing", interval: "month" });

  // Older cached buttons and campaign links cannot sell a subscription, even with Clinic forced on.
  const who = "buyer@riverside-schools.org";
  const active = mkSub("sub_preserved", { slp: who, plan: "slp-pro", status: "active", interval: "month" });
  const before = JSON.stringify(active);
  S.calls.length = 0;
  for (const [route, url, needsAuth] of [
    [R.plan, "/api/slp/plan", true], [R.portal, "/api/slp/plan/portal", true],
    [R.buy, "/api/slp/checkout", false], [R.buyOld, "/api/slp/buy", false],
  ]) {
    if (needsAuth) ok(url + " still requires sign-in", (await call(route, "POST", url)).status === 401);
    for (const body of [{}, { plan: "clinic" }, { plan: "caseload" }, { plan: "self" }, { plan: "pro" },
      { plan: "pro", offer: "cyber-annual-2026" }, { plan: "pro", offer: "discount-2026" }]) {
      const r = await call(route, "POST", url, { as: needsAuth ? who : undefined, body });
      ok(url + " gracefully retires " + JSON.stringify(body), r.status === 410 && r.json?.retired === true &&
        !r.json?.url && r.json?.error === "Free for you and every family you work with.", JSON.stringify(r.json));
    }
  }
  ok("no purchase, coupon, portal or billing mutation", !S.calls.length && before === JSON.stringify(active), JSON.stringify(S.calls));
  S.subs.delete("sub_preserved");
  ok("the free stamp stays distinct from grandfathered and legacy paid records",
    !C.grandfathered({ terms: C.FREE_THERAPIST_TERMS }) && !C.proTerms({ terms: C.FREE_THERAPIST_TERMS }));
  const st3 = await C.planStatus("era3@riverside-schools.org", { kv, stripe: client, force: true });
  // Legacy billing reconciliation never looks for a plan predating the account.
  ok("…and a Pro-era account never has a retired plan searched for (Sona Pro and Sona Clinic only)",
    st3.active === false && S.calls.filter((c) => c[0] === "subscriptions.search").every((c) => /metadata\['plan'\]:'slp-(pro|clinic)'$/.test(c[1])), JSON.stringify(S.calls));

  const lk = "locked@riverside-schools.org";
  seedAcct(lk, { terms: C.PRO_TERMS, code: "locked-k4", familyKey: "LOCKKEY2" });
  let r = await call(R.plan, "GET", "/api/slp/plan", { as: lk });
  ok("new dashboard has free access without pricing or a trial offer",
    r.status === 200 && r.json.dashboard.open && r.json.active && r.json.self.active && r.json.source === "free" &&
    !r.json.pro.active && !r.json.pro.offer && !r.json.clinic.offer &&
    !/price|trial|checkout|\$/i.test(JSON.stringify(r.json)), JSON.stringify(r.json));
  const hw = { title: "R at the start", sounds: ["R"], pos: "i", repsPerDay: 20 };
  hash(A.rosterKey("locked-k4")).set("kidL", JSON.stringify({ childId: "kidL", child: "Lia", age: "6", at: iso() }));
  hash(A.rosterKey("locked-k4")).set("kidM", JSON.stringify({ childId: "kidM", child: "Max", age: "7", at: iso() }));
  const gates = [
    ["the caseload", R.roster, "GET", "/api/slp", undefined],
    ["the homework list", R.homework, "GET", "/api/slp/homework", undefined],
    ["assigning homework", R.homework, "POST", "/api/slp/homework", { childId: "kidL", hw }],
    ["archiving a child", R.child, "POST", "/api/slp/child", { childId: "kidL", action: "archive" }],
    ["adding a child", R.invite, "POST", "/api/slp/invite", { label: "MK", sounds: ["S"] }],
  ];
  S.calls.length = 0;
  for (const [name, route, m, url, body] of gates) {
    const guest = await call(route, m, url, { body });
    ok(name + " requires sign-in", guest.status === 401);
    const x = await call(route, m, url, { as: lk, body });
    ok(name + " works without a subscription", x.status === 200 && x.json.ok && !x.json.needPlan, JSON.stringify(x.json));
  }
  ok("no Stripe needed for dashboard actions", !S.calls.length, JSON.stringify(S.calls));
  const delKid = await call(R.child, "DELETE", "/api/slp/child", { as: lk, body: { childId: "kidL" } });
  ok("…but removing a child always works, paid or not", delKid.status === 200 && delKid.json.ok === true && delKid.json.removed === "kidL", JSON.stringify(delKid));
  const clr = await call(R.homework, "POST", "/api/slp/homework", { as: lk, body: { childId: "kidM", action: "clear" } });
  ok("…and so does clearing a child's homework", clr.status === 200 && clr.json.cleared === true, JSON.stringify(clr));
  const delInv = await call(R.invite, "DELETE", "/api/slp/invite", { as: lk, body: { token: "ABCDEFGHJK23" } });
  ok("…and deleting an invite (it reaches the lookup: no 402)", delInv.status !== 402 && delInv.json.needPlan !== true, JSON.stringify(delInv));
  const famLocked = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "locked-k4", ticket: A.signTicket("locked-k4", 400, "kidL2") } });
  ok("a linked family gets Premium without a plan", famLocked.json.covered === true);

  // A previously opened trial checkout returns.
  const tEnd = nowS() + 14 * 86400;
  mkSub("sub_lk_pro", { slp: lk, plan: "slp-pro", customer: "cus_lk", status: "trialing", interval: "month", periodEnd: tEnd });
  S.subs.get("sub_lk_pro").trial_end = tEnd;
  S.sessions.set("cs_test_lockedprotrial1", { id: "cs_test_lockedprotrial1", status: "complete", metadata: { plan: "slp-pro", slp: lk }, subscription: "sub_lk_pro" });
  r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_lockedprotrial1", { as: lk });
  ok("old trial receipts still mirror the original trial and its end date",
    r.json.activated === true && r.json.activatedPlan === "pro" && r.json.pro.active &&
    storedPro(lk)?.sub === "sub_lk_pro" && storedPro(lk)?.trialEnd === tEnd, JSON.stringify(r.json));
  ok("billing does not change the free access or advertise a plan",
    r.json.dashboard.open && r.json.active && r.json.source === "free" && r.json.self.active && !r.json.pro.offer);
  const ros = await call(R.roster, "GET", "/api/slp", { as: lk });
  ok("…so the caseload reads", ros.status === 200 && ros.json.ok === true && Array.isArray(ros.json.kids), JSON.stringify(ros));
  const famT = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "locked-k4", ticket: A.signTicket("locked-k4", 400, "kidL3") } });
  const ownT = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "locked-k4", ticket: A.signTicket("locked-k4", 400, "phoneL", { self: true }) } });
  ok("…their families and their own phone are covered", famT.json.covered === true && ownT.json.covered === true, JSON.stringify([famT.json, ownT.json]));
  // Simulate a legacy subscription ending in Stripe. The app does not cancel it.
  S.subs.get("sub_lk_pro").status = "canceled";
  KV.K.delete("slpplan-pro:" + lk);
  r = await call(R.plan, "GET", "/api/slp/plan", { as: lk });
  ok("a lapsed trial still covers the clinician and their families",
    r.json.dashboard.open && r.json.self.active && r.json.active && !r.json.pro.active && !r.json.pro.offer);
  ok("the lapsed trial still has a full caseload", (await call(R.roster, "GET", "/api/slp", { as: lk })).status === 200);
}

// ═════════════════════════ the yearly plans sold until 12 Nov 2026 keep working ═════════════════════════
{
  // Retired from sale, not cancelled. A clinician who bought both (29 Sep –
  // 12 Nov 2026) keeps them renewing and keeps everything they cover; the
  // success redirect of a checkout opened before the change still activates.
  const nu = "newbie@riverside-schools.org";
  seedAcct(nu, { code: "newbie-k4", familyKey: "NEWBKEY2" });
  const end = nowS() + 365 * 86400;
  mkSub("sub_newbie_self", { slp: nu, plan: "slp-self", customer: "cus_newbie", periodEnd: end });
  S.sessions.set("cs_test_newbieselfbuy01", { id: "cs_test_newbieselfbuy01", status: "complete", metadata: { plan: "slp-self", slp: nu }, subscription: "sub_newbie_self" });
  let r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_newbieselfbuy01", { as: nu });
  ok("an old own-phone checkout still activates and is mirrored, preserving free access",
    r.json.activated && r.json.activatedPlan === "self" && r.json.self.active && r.json.active &&
    storedSelf(nu)?.periodEnd === end && storedSelf(nu)?.customer === "cus_newbie", JSON.stringify(r.json));

  mkSub("sub_newbie_case", { slp: nu, customer: "cus_newbie", addon: true, periodEnd: end });
  S.sessions.set("cs_test_newbiecaseload1", { id: "cs_test_newbiecaseload1", status: "complete", metadata: { plan: "slp-caseload", slp: nu, addon: "1" }, subscription: "sub_newbie_case" });
  r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_newbiecaseload1", { as: nu });
  ok("a yearly caseload add-on still activates: the caseload is covered, activatedPlan \"caseload\", own Premium still on",
    r.json.activatedPlan === "caseload" && r.json.active === true && r.json.source === "free" && r.json.self.active === true, JSON.stringify(r.json));
  const fam = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "newbie-k4", ticket: A.signTicket("newbie-k4", 400, "kidN") } });
  const own = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "newbie-k4", ticket: A.signTicket("newbie-k4", 400, "phoneN", { self: true }) } });
  ok("…so their families are covered, and so is their own phone", fam.json.covered === true && own.json.covered === true, JSON.stringify([fam.json, own.json]));

  // they cancel their own and keep the caseload: the families stay covered, their own phone does not
  S.subs.get("sub_newbie_self").status = "canceled";
  KV.K.delete("slpplan-self:" + nu);
  const own2 = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "newbie-k4", ticket: A.signTicket("newbie-k4", 400, "phoneN", { self: true }) } });
  const fam2 = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "newbie-k4", ticket: A.signTicket("newbie-k4", 400, "kidN") } });
  ok("own-phone access remains free after cancellation", own2.json.covered && fam2.json.covered);
}

// ═════════════════════════ GET /api/slp/plan?session= — activation ═════════════════════════
{
  const me = "buyer@riverside-schools.org";
  const r0 = await call(R.plan, "GET", "/api/slp/plan");
  ok("the plan status needs a signed-in clinician (401)", r0.status === 401);

  let r = await call(R.plan, "GET", "/api/slp/plan", { as: me });
  ok("a clinician without a plan has full access", r.status === 200 && r.json.active && r.json.source === "free" && r.json.self.active);
  ok("…and a dashboard open: they signed up 24–29 Sep, when it was free", r.json.dashboard.open === true, JSON.stringify(r.json.dashboard));

  const end = nowS() + 365 * 86400;
  mkSub("sub_other", { slp: "someone@else.org", periodEnd: end });
  S.sessions.set("cs_test_otherclinician01", { id: "cs_test_otherclinician01", status: "complete", metadata: { plan: "slp-caseload", slp: "someone@else.org" }, subscription: "sub_other" });
  r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_otherclinician01", { as: me });
  ok("a session another clinician paid for stores NOTHING for this one", r.json.activated === false && r.json.active === true && !(storedPlan(me) || {}).sub, JSON.stringify(storedPlan(me)));

  mkSub("sub_open", { slp: me });
  S.subs.get("sub_open").metadata.slp = me;
  S.sessions.set("cs_test_notfinished0001", { id: "cs_test_notfinished0001", status: "open", metadata: { plan: "slp-caseload", slp: me }, subscription: "sub_open" });
  r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_notfinished0001", { as: me });
  ok("an unfinished checkout (status open) stores nothing", r.json.activated === false && !(storedPlan(me) || {}).sub);
  S.subs.delete("sub_open");

  mkSub("sub_family", { plan: null, tier: "charter" });
  S.sessions.set("cs_test_familypurchase1", { id: "cs_test_familypurchase1", status: "complete", metadata: { tier: "charter" }, subscription: "sub_family" });
  r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_familypurchase1", { as: me });
  ok("a family's purchase is not a caseload plan: nothing stored", r.json.activated === false && !(storedPlan(me) || {}).sub && !(storedSelf(me) || {}).sub && !("activatedPlan" in r.json));

  S.calls.length = 0;
  r = await call(R.plan, "GET", "/api/slp/plan?session=not-a-session", { as: me });
  ok("a malformed id is refused without asking Stripe", r.json.activated === false && count((c) => c[0] === "checkout.sessions.retrieve") === 0);

  mkSub("sub_good", { slp: me, periodEnd: end, customer: "cus_buyer" });
  S.sessions.set("cs_test_goodcheckout001", { id: "cs_test_goodcheckout001", status: "complete", metadata: { plan: "slp-caseload", slp: me }, subscription: "sub_good" });
  r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_goodcheckout001", { as: me });
  const rec = storedPlan(me);
  ok("the clinician's own finished checkout activates the plan", r.json.activated === true && r.json.active === true && r.json.source === "free", JSON.stringify(r.json));
  ok("…with the renewal date off the subscription ITEM (where Stripe now keeps it)", rec.periodEnd === end && rec.cancelAtPeriodEnd === false, JSON.stringify(r.json));
  ok("…mirrored under slpplan:<email> as { sub, customer, status, periodEnd, cancelAtPeriodEnd, checkedAt, addon }",
    rec && Object.keys(rec).sort().join() === "addon,cancelAtPeriodEnd,checkedAt,customer,periodEnd,status,sub" && rec.sub === "sub_good" && rec.customer === "cus_buyer" && rec.status === "active", JSON.stringify(rec));
  ok("…and the answer names which plan the session was", r.json.activatedPlan === "caseload", JSON.stringify(r.json));
  const acct = JSON.parse(KV.K.get("slpacct:" + me));
  ok("…and never on the account JSON (two routes rewrite that whole)", !("plan" in acct) && !("sub" in acct) && !("status" in acct), JSON.stringify(acct));
  ok("…nor written under any key starting slpacct: (lib/founder scans that prefix as the account list)",
    KV.log.filter((c) => c[0] === "SET" && c[1].startsWith("slpacct:")).every((c) => { try { return !("sub" in JSON.parse(c[2])) && !("periodEnd" in JSON.parse(c[2])); } catch { return false; } }));

  // 24 Sep 2026 — activation is RETRYABLE. A Stripe blip while reading the
  // session used to come back as a plain activated:false; the dashboard then
  // dropped the id, and "Check again" could only wait on the search index.
  const retrier = "retrier@riverside-schools.org";
  seedAcct(retrier, { code: "retry-k4", familyKey: "RETRYKY2" });
  mkSub("sub_retrier", { slp: retrier, customer: "cus_retrier" });
  S.sessions.set("cs_test_retrycheckout01", { id: "cs_test_retrycheckout01", status: "complete", metadata: { plan: "slp-caseload", slp: retrier }, subscription: "sub_retrier" });
  S.down = true;
  r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_retrycheckout01", { as: retrier });
  S.down = false;
  ok("a Stripe blip on activation answers activated:false WITH retry:true — and remembers no \"no plan\"",
    r.status === 200 && r.json.ok && r.json.activated === false && r.json.retry === true && !KV.K.has("slpplan:" + retrier), JSON.stringify(r.json));
  r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_retrycheckout01", { as: retrier });
  ok("…and the same session asked again activates the plan", r.json.activated === true && r.json.active === true && !("retry" in r.json), JSON.stringify(r.json));
  r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_otherclinician01", { as: retrier });
  ok("…while a REFUSAL (another clinician's session) never says retry", r.json.activated === false && !("retry" in r.json), JSON.stringify(r.json));
}

// ═════════════════════════ the mirror: ten minutes, and Stripe outages keep the answer ═════════════════════════
{
  const me = "buyer@riverside-schools.org";
  await C.planStatus(me); // warm all historical billing mirrors
  S.calls.length = 0;
  await C.planStatus(me);
  ok("a fresh mirror (under ten minutes) costs no Stripe call", count((c) => c[0].startsWith("subscriptions.")) === 0, JSON.stringify(S.calls));

  const old = { ...storedPlan(me), checkedAt: Date.now() - 11 * 60 * 1000 };
  KV.K.set("slpplan:" + me, JSON.stringify(old));
  S.down = true;
  let legacy = await C.planStatus(me);
  S.down = false;
  ok("a ten-minute-old mirror is re-checked — and when Stripe is DOWN the last status stands (still covered)",
    legacy.active === true && legacy.source === "paid", JSON.stringify(legacy));
  ok("…and the mirror is left exactly as it was", JSON.stringify(storedPlan(me)) === JSON.stringify(old));

  S.subs.get("sub_good").cancel_at_period_end = true;
  KV.K.set("slpplan:" + me, JSON.stringify({ ...old }));
  legacy = await C.planStatus(me);
  ok("cancellation at the end of the paid year is mirrored", legacy.active === true && legacy.cancelAtPeriodEnd === true, JSON.stringify(legacy));

  S.subs.get("sub_good").status = "canceled";
  KV.K.set("slpplan:" + me, JSON.stringify({ ...old }));
  legacy = await C.planStatus(me);
  ok("…and when Stripe says canceled, the billing mirror is inactive", legacy.active === false && legacy.source === "none" && storedPlan(me).status === "canceled", JSON.stringify(storedPlan(me)));
  S.subs.get("sub_good").status = "active"; S.subs.get("sub_good").cancel_at_period_end = false;
  const r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_goodcheckout001", { as: me });
  ok("…and activating the same finished checkout again is harmless: receipt remains active", r.json.activated === true && r.json.active === true, JSON.stringify(r.json));

  // RECOVERY: paid, but the success redirect never came back
  const lost = "lost@riverside-schools.org";
  seedAcct(lost, { code: "lost-k4", familyKey: "LOSTKEY2" });
  mkSub("sub_lost", { slp: lost, customer: "cus_lost" });
  S.searchNoise = [JSON.parse(JSON.stringify({ ...S.subs.get("sub_other") }))];      // a search hit that is not theirs
  legacy = await C.planStatus(lost);
  ok("a plan the dashboard never saw activate is recovered by searching Stripe for its stamps",
    legacy.active === true && legacy.source === "paid" && storedPlan(lost).sub === "sub_lost", JSON.stringify(legacy));
  const qs = S.calls.filter((c) => c[0] === "subscriptions.search").map((c) => c[1]);
  ok("…asking for exactly metadata slp + plan", qs.includes("metadata['slp']:'lost@riverside-schools.org' AND metadata['plan']:'slp-caseload'") &&
    qs.every((q) => /^metadata\['slp'\]:'[^']+' AND metadata\['plan'\]:'slp-(caseload|self|pro|clinic)'$/.test(q)), JSON.stringify(qs));
  const nobody = "nobody@riverside-schools.org";
  seedAcct(nobody);
  legacy = await C.planStatus(nobody);
  ok("…and a search hit stamped for ANOTHER clinician covers nobody", legacy.active === false, JSON.stringify(legacy));
  S.searchNoise = [];
}


// ═════════════════════════ POST /api/portal — the FAMILY billing portal refuses a clinician's receipt ═════════════════════════
{
  // 24 Sep 2026: a clinician's checkout returns to slp.html?plan_session=cs_…,
  // so that id sits in their address bar and history. /api/portal turns a
  // session id into its customer's billing page with no sign-in — so a
  // caseload session is refused there; the clinician's own portal is behind
  // their dashboard session.
  S.sessions.get("cs_test_goodcheckout001").customer = "cus_buyer";       // a real customer: without the refusal it WOULD open
  S.calls.length = 0;
  let r = await call(R.famPortal, "POST", "/api/portal", { body: { session_id: "cs_test_goodcheckout001" } });
  ok("the family portal refuses a caseload checkout session (403) and opens nothing",
    r.status === 403 && r.json.ok === false && count((c) => c[0] === "billingPortal.sessions.create") === 0, JSON.stringify(r));
  S.sessions.get("cs_test_newbieselfbuy01").customer = "cus_newbie";
  r = await call(R.famPortal, "POST", "/api/portal", { body: { session_id: "cs_test_newbieselfbuy01" } });
  ok("…and a clinician's OWN-Premium session too (29 Sep 2026)", r.status === 403 && count((c) => c[0] === "billingPortal.sessions.create") === 0, JSON.stringify(r));
  S.sessions.get("cs_test_familypurchase1").customer = "cus_family1";
  r = await call(R.famPortal, "POST", "/api/portal", { body: { session_id: "cs_test_familypurchase1" } });
  const fam = (S.calls.find((c) => c[0] === "billingPortal.sessions.create") || [])[1];
  ok("…while a family's own session still opens the family portal", r.status === 200 && r.json.ok && fam && fam.customer === "cus_family1", JSON.stringify([r.json, fam]));
}

// ═════════════════════════ POST /api/slp/covered — the family device's question ═════════════════════════
{
  // Both 24–29 Sep accounts: their own phone is free with a work email.
  seedAcct("unpaid@riverside-schools.org", { ...EARLY, code: "unpaid-k4", familyKey: "UNPAIDK2" });
  seedAcct("gmailslp@gmail.com", { ...EARLY, code: "gmail-k4", familyKey: "GMAILKY2" });
  const tk = (code, o) => A.signTicket(code, 400, "kid1", o);

  let r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4", ticket: "not.a-ticket" } });
  ok("a bad ticket is refused: 401 { ok:false }", r.status === 401 && r.json.ok === false);
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4", ticket: tk("unpaid-k4") } });
  ok("…so is a real ticket for ANOTHER clinician's code", r.status === 401);
  // 24 Sep 2026: this pin read "…and an expired one" → 401. It was the
  // freeze: redeem is the only mint, the device reads a 401 as "change
  // nothing", so at day 400 coverage stuck in its last state for good. An
  // expired ticket whose signature and code are good now gets the truth and
  // a new ticket (below); what stays a 401 is a FORGED one.
  const expired = A.signTicket("gf-k4", -1, "kid1");
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4", ticket: expired.split(".")[0] + ".forged-signature-xyz" } });
  ok("…and an expired ticket with a forged signature", r.status === 401 && !("ticket" in (r.json || {})));
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4", ticket: A.signTicket("unpaid-k4", -1, "kid1") } });
  ok("…and an expired ticket for another clinician's code", r.status === 401 && !("ticket" in (r.json || {})));
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4" } });
  ok("…and none at all: knowing a code is not enough to learn whether a clinician pays", r.status === 401);

  const before = KV.log.length;
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "GF-K4", ticket: tk("gf-k4") } });
  ok("a family of a GRANDFATHERED clinician is covered (the code in any case)", r.status === 200 && r.json.ok && r.json.covered === true, JSON.stringify(r));
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "buyer-k4", ticket: tk("buyer-k4") } });
  ok("a family of a PAYING clinician is covered", r.json.covered === true, JSON.stringify(r.json));
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "unpaid-k4", ticket: tk("unpaid-k4") } });
  ok("a family of an unpaid clinician is covered", r.status === 200 && r.json.covered === true);
  const writes = KV.log.slice(before).filter((c) => !/^rl:/.test(c[1] || "") && /^(SET|INCR|HSET|HSETNX|DEL|GETDEL|HDEL)$/.test(c[0]) && !/^slpplan(-self|-pro|-clinic)?:/.test(c[1]));
  ok("asking is not joining: no slpredeem INCR, no roster write, nothing but the mirror",
    !KV.log.slice(before).some((c) => /^slpredeem:/.test(c[1] || "")) && writes.length === 0, JSON.stringify(writes));

  ok("a ticket in the first half of its life is answered with no replacement", !("ticket" in r.json), JSON.stringify(r.json));

  // ── an EXPIRED (but genuinely signed) ticket: the truth, and a fresh ticket ──
  const DAY = 86400000;
  const fresh = (j, code, cid, self) => {
    const t = j && j.ticket ? A.readTicket(j.ticket, code) : null;          // STRICT read: the new one must be good on every route
    return !!t && t.cid === cid && (self ? t.self === 1 : !("self" in t)) && Math.abs(t.exp - (Date.now() + 400 * DAY)) < 60000;
  };
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4", ticket: A.signTicket("gf-k4", -30, "kidG") } });
  ok("an EXPIRED ticket from a GRANDFATHERED clinician's family: covered — and a fresh 400-day ticket, same code and child",
    r.status === 200 && r.json.covered === true && fresh(r.json, "gf-k4", "kidG", false), JSON.stringify(r.json));
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "buyer-k4", ticket: A.signTicket("buyer-k4", -30, "kidP") } });
  ok("…from a PAYING clinician's family: covered, and a fresh ticket (a clinician who started paying late reaches them)",
    r.status === 200 && r.json.covered === true && fresh(r.json, "buyer-k4", "kidP", false), JSON.stringify(r.json));
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "unpaid-k4", ticket: A.signTicket("unpaid-k4", -30, "kidU") } });
  ok("a family of an unpaid clinician also gets a fresh ticket",
    r.status === 200 && r.json.ok === true && r.json.covered === true && fresh(r.json, "unpaid-k4", "kidU", false), JSON.stringify(r.json));
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4", ticket: A.signTicket("gf-k4", 150, "kidH") } });
  ok("a ticket past HALF its life (fewer than 200 days left) is renewed on a 200, before it ever expires",
    r.status === 200 && fresh(r.json, "gf-k4", "kidH", false), JSON.stringify(r.json));
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4", ticket: A.signTicket("gf-k4", 250, "kidY") } });
  ok("…one with more than 200 days left is not", r.status === 200 && !("ticket" in r.json), JSON.stringify(r.json));
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "unpaid-k4", ticket: A.signTicket("unpaid-k4", -5, "phoneS", { self: true }) } });
  ok("an expired OWN-PHONE ticket keeps its self flag in the new one — renewal never widens or narrows the proof",
    r.status === 200 && r.json.covered === true && fresh(r.json, "unpaid-k4", "phoneS", true), JSON.stringify(r.json));
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gone-k4", ticket: A.signTicket("gone-k4", -5, "kidZ") } });
  ok("a code nobody owns: \"not covered\", and no new ticket (no clinician left to prove anything to)",
    r.status === 200 && r.json.covered === false && !("ticket" in r.json), JSON.stringify(r.json));
  KV.K.set("slpcode:orphan-k4", "removed@example.org");
  for (const self of [false, true]) {
    const ticket = A.signTicket("orphan-k4", -5, "oldDevice", { self });
    const orphan = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "orphan-k4", ticket } });
    ok("a leftover code with no account cannot renew a " + (self ? "clinician" : "family") + " ticket",
      orphan.status === 200 && orphan.json.covered === false && !orphan.json.ticket);
  }
  KV.K.delete("slpcode:orphan-k4");
  KV.down = true;
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4", ticket: A.signTicket("gf-k4", -5, "kidD") } });
  KV.down = false;
  ok("…and a 503 hands out no ticket", r.status === 503 && !("ticket" in r.json));
  ok("the route reads tickets with ignoreExpiry (the date only) and mints with signTicket(t.code, 400, cid, { self })",
    /readTicket\(String\(body\.ticket \|\| ""\), code, \{ ignoreExpiry: true, allowPersonal: true \}\)/.test(read("app/api/slp/covered/route.ts")) &&
    /signTicket\(t\.code, TICKET_DAYS, t\.cid \|\| "", \{ self: t\.self === 1 \}\)/.test(read("app/api/slp/covered/route.ts")) &&
    /const TICKET_DAYS = 400;/.test(read("app/api/slp/covered/route.ts")));
  ok("…and every route that WRITES still refuses an expired ticket (strict readTicket)",
    A.readTicket(A.signTicket("gf-k4", -1, "kid1"), "gf-k4") === null && !!A.readTicket(A.signTicket("gf-k4", -1, "kid1"), "gf-k4", { ignoreExpiry: true }) &&
    A.readTicket(expired.split(".")[0] + ".forged", "gf-k4", { ignoreExpiry: true }) === null);

  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "unpaid-k4", ticket: tk("unpaid-k4", { self: true }) } });
  ok("clinician phone remains covered with no plan", r.json.covered === true);
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gmail-k4", ticket: tk("gmail-k4", { self: true }) } });
  ok("personal email requires no special approval", r.json.covered === true);
  seedAcct("workonly@riverside-schools.org", { code: "workonly-k4", familyKey: "WORKKEY2" });
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "workonly-k4", ticket: tk("workonly-k4", { self: true }) } });
  ok("work email requires no plan either", r.status === 200 && r.json.covered === true);
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4", ticket: tk("gf-k4", { self: true }) } });
  ok("…while a grandfathered clinician's own phone is covered, as promised", r.json.covered === true, JSON.stringify(r.json));

  KV.down = true;
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4", ticket: tk("gf-k4") } });
  KV.down = false;
  ok("when the store cannot answer: 503, so the device keeps what it had — never \"your Premium ended\"", r.status === 503 && r.json.ok === false);
  const good = tk("gf-k4");
  const sec = process.env.SLP_AUTH_SECRET;
  delete process.env.SLP_AUTH_SECRET; process.env.VERCEL_ENV = "production";
  r = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "gf-k4", ticket: good } });
  process.env.SLP_AUTH_SECRET = sec; delete process.env.VERCEL_ENV;
  ok("…and a deployment that can verify no ticket at all (production, no secret) says 503, not \"your proof is bad\"", r.status === 503, JSON.stringify(r));
  const src = noComments(read("app/api/slp/covered/route.ts"));
  ok("the route reads the ticket with readTicket(ticket, code), is rate limited and asks for no sharing consent",
    /readTicket\(/.test(src) && /rateLimit\(req, \{ key: "slpcovered"/.test(src) && !/consent|slpredeem|readSession/.test(src));
}

// ═════════════════════════ POST /api/slp/redeem — 60, or 300 when covered; the own-phone token ═════════════════════════
{
  const redeem = (body) => call(R.redeem, "POST", "/api/slp/redeem", { body });
  KV.K.set("slpredeem:unpaid-k4", "60");
  let r = await redeem({ code: "unpaid-k4", key: "UNPAIDK2", childId: "kid9" });
  ok("a code with no plan admits more than 60 families", r.status === 200 && r.json.valid);
  KV.K.set("slpredeem:gf-k4", "60");
  r = await redeem({ code: "gf-k4", key: "GFKEY234", childId: "kid9" });
  ok("a COVERED code (grandfathered) goes past 60", r.status === 200 && r.json.valid === true, JSON.stringify(r));
  KV.K.set("slpredeem:buyer-k4", "150");
  r = await redeem({ code: "buyer-k4", key: "BUYKEY23", childId: "kid9" });
  ok("…and so does a paid one", r.status === 200 && r.json.valid === true, JSON.stringify(r));
  KV.K.set("slpredeem:gf-k4", "300");
  r = await redeem({ code: "gf-k4", key: "GFKEY234", childId: "kid9" });
  ok("…and past 300 too: a covered link has no cap (12 Nov 2026, \"unlimited families\")", r.status === 200 && r.json.valid === true, JSON.stringify(r));
  KV.K.set("slpredeem:gf-k4", "100000");
  r = await redeem({ code: "gf-k4", key: "GFKEY234", childId: "kid9" });
  ok("…however far past, still counted", r.status === 200 && r.json.valid === true && KV.K.get("slpredeem:gf-k4") === "100001", JSON.stringify(r));
  KV.K.set("slpredeem:racer-k4", "500");
  r = await redeem({ code: "racer-k4", key: "RACEKEY2", childId: "kid9" });
  ok("…a Sona Pro link while it is on: past 500, valid", r.status === 200 && r.json.valid === true, JSON.stringify(r));
  KV.K.set("slpredeem:locked-k4", "60");
  r = await redeem({ code: "locked-k4", key: "LOCKKEY2", childId: "kid9" });
  ok("a code with a lapsed plan admits more than 60 families", r.status === 200 && r.json.valid);

  // the own-phone token: single use, bound to its clinician, spent only on success
  KV.K.set("slpself:unpaid-k4:TOKENabc123", "unpaid@riverside-schools.org");
  KV.K.set("slpredeem:unpaid-k4", "0");
  r = await redeem({ code: "unpaid-k4", key: "WRONGKEY", childId: "kid9", me: "TOKENabc123" });
  ok("a wrong key does not spend the clinician's link", r.json.valid === false && KV.K.has("slpself:unpaid-k4:TOKENabc123"));
  r = await redeem({ code: "unpaid-k4", key: "UNPAIDK2", childId: "phone1", me: "TOKENabc123" });
  const t1 = A.readTicket(r.json.ticket, "unpaid-k4");
  ok("the right key plus the token mints a ticket marked self: 1", t1 && t1.self === 1 && t1.cid === "phone1", JSON.stringify(t1));
  ok("…and the token is gone (GETDEL: it works once)", !KV.K.has("slpself:unpaid-k4:TOKENabc123"));
  r = await redeem({ code: "unpaid-k4", key: "UNPAIDK2", childId: "phone2", me: "TOKENabc123" });
  const t2 = A.readTicket(r.json.ticket, "unpaid-k4");
  ok("…so a second phone on the same link is an ordinary family ticket", r.json.valid && t2 && !("self" in t2), JSON.stringify(t2));
  KV.K.set("slpself:unpaid-k4:TOKENfor0ther", "someone@else.org");
  r = await redeem({ code: "unpaid-k4", key: "UNPAIDK2", childId: "phone3", me: "TOKENfor0ther" });
  ok("a token stored for anyone but this code's owner mints nothing", !("self" in (A.readTicket(r.json.ticket, "unpaid-k4") || {})));
  r = await redeem({ code: "unpaid-k4", key: "UNPAIDK2", childId: "phone4" });
  ok("an ordinary redeem is exactly what it was: valid, unbound to self", r.json.valid && !("self" in A.readTicket(r.json.ticket, "unpaid-k4")));

  // Keep both counters across code changes, without capping valid accounts.
  const ren = "renamer@clinic.org";
  seedAcct(ren, { terms: false, code: "ren-a1", familyKey: "RENKEY23" });           // grandfathered: no cap
  r = await redeem({ code: "ren-a1", key: "RENKEY23", childId: "kidA" });
  ok("a redeem counts against the owner too: slpredeem-owner:<email>, the same 400-day window",
    r.json.valid === true && KV.K.get("slpredeem-owner:" + ren) === "1" && KV.TTL.get("slpredeem-owner:" + ren) === 400 * 86400, KV.K.get("slpredeem-owner:" + ren));
  r = await call(R.account, "POST", "/api/slp/account", { as: ren, body: { code: "ren-a2" } });
  ok("(the clinician claims a second code — the first keeps redeeming)", r.status === 200 && r.json.code === "ren-a2" && KV.K.get("slpcode:ren-a1") === ren);
  KV.K.set("slpredeem-owner:" + ren, "300");
  r = await redeem({ code: "ren-a2", key: "RENKEY23", childId: "kidB" });
  ok("a covered clinician past 300 families keeps going on a new code — still counted, per code and per owner",
    r.status === 200 && r.json.valid === true && KV.K.get("slpredeem:ren-a2") === "1" && KV.K.get("slpredeem-owner:" + ren) === "301", JSON.stringify(r));
  r = await redeem({ code: "ren-a1", key: "RENKEY23", childId: "kidC" });
  ok("…and on the old code", r.status === 200 && r.json.valid === true);
  seedAcct("renamer2@riverside-schools.org", { code: "rn-b1", familyKey: "RNBKEY23" });
  KV.K.set("slpredeem-owner:renamer2@riverside-schools.org", "60");
  r = await redeem({ code: "rn-b1", key: "RNBKEY23", childId: "kidD" });
  ok("the owner count never caps a current account", r.status === 200 && r.json.valid);
  KV.K.set("slpredeem:unpaid-k4", "60");
  r = await redeem({ code: "unpaid-k4", key: "UNPAIDK2", childId: "kidE" });
  ok("the code count never caps a current account", r.status === 200 && r.json.valid);
  ok("…and the old \"fresh link\" advice is gone from the route", !/fresh link/.test(noComments(read("app/api/slp/redeem/route.ts"))));
}

// ═════════════════════════ POST /api/slp/self — the clinician's own phone ═════════════════════════
{
  const gm = "gmailslp@gmail.com";
  let r = await call(R.self, "POST", "/api/slp/self", { body: { action: "send" } });
  ok("the own-phone link needs a signed-in clinician (401)", r.status === 401);
  RESEND.sent.length = 0;
  r = await call(R.self, "POST", "/api/slp/self", { as: gm, body: { action: "send" } });
  ok("a verified personal email gets a link without approval", r.status === 200 && r.json.sent && RESEND.sent.length === 1);

  const acctBefore = KV.K.get("slpacct:" + gm);
  r = await call(R.self, "POST", "/api/slp/self", { as: gm, body: { action: "request" } });
  ok("legacy requests need no approval and never change the account",
    r.status === 409 && r.json.error === "Your own Premium is already on." &&
    !KV.H.has("slpaccess:" + gm) && KV.K.get("slpacct:" + gm) === acctBefore);

  // the founder's approval
  r = await call(R.approve, "POST", "/api/founders/approve", { body: { email: gm } });
  ok("approval needs the founder key: none → 401", r.status === 401);
  r = await call(R.approve, "POST", "/api/founders/approve", { body: { email: gm }, headers: { "x-founder-key": "founder-key-for-tests-WRONG" } });
  ok("…a wrong one → 401", r.status === 401);
  const fk = process.env.FOUNDER_KEY; delete process.env.FOUNDER_KEY;
  r = await call(R.approve, "POST", "/api/founders/approve", { body: { email: gm }, headers: { "x-founder-key": fk } });
  ok("…no FOUNDER_KEY configured → 503, never open", r.status === 503);
  process.env.FOUNDER_KEY = fk;
  r = await call(R.approve, "POST", "/api/founders/approve", { body: { email: "typo@gmial.com" }, headers: { "x-founder-key": fk } });
  ok("…an address with no account → 404, so a typo approves nobody", r.status === 404);
  r = await call(R.approve, "POST", "/api/founders/approve", { body: { email: " GmailSLP@Gmail.com " }, headers: { "x-founder-key": fk } });
  ok("…the right key approves the account (email normalised)", r.status === 200 && r.json.ok && (KV.H.get("slpaccess:" + gm) || new Map()).get("approved") === "1", JSON.stringify(r.json));
  await call(R.self, "POST", "/api/slp/self", { as: gm, body: { action: "request" } });
  ok("…and a request landing afterwards cannot un-approve them (separate hash fields)", (KV.H.get("slpaccess:" + gm) || new Map()).get("approved") === "1");

  RESEND.sent.length = 0;
  r = await call(R.self, "POST", "https://speaksona.com/api/slp/self", { as: gm, body: { action: "send", email: "attacker@evil.test", to: "attacker@evil.test" } });
  const mail = RESEND.sent[0] || {};
  ok("once approved, the link is sent: { ok, sent:true }", r.status === 200 && r.json.ok && r.json.sent === true, JSON.stringify(r));
  ok("…to the ACCOUNT's own address and nowhere else, whatever the body says", RESEND.sent.length === 1 && JSON.stringify(mail.to) === JSON.stringify([gm]), JSON.stringify(mail.to));
  const m = /\/join\.html\?slp=GMAIL-K4&k=GMAILKY2&me=([A-Za-z0-9_-]+)/.exec(mail.text || "");
  ok("…carrying the family link plus an own-phone token", !!m && mail.text.includes("https://app.speaksona.com/join.html?") && (mail.html || "").includes("&amp;me=" + (m && m[1])), mail.text);
  // 24 Sep 2026: this email said "It works once, on one phone". Each link
  // works once, but three a day may be sent and nothing retires an earlier
  // device — so "one phone" was a limit the server does not keep (how many
  // devices is Travis's open call). It now says what IS kept, in the words
  // the dashboard and the Terms use.
  ok("…and never promises \"one phone\": your own phone or tablet, each link works once",
    !/one phone/i.test(mail.subject + mail.html + mail.text) && /your own phone or tablet/.test(mail.text) && /Each link works once and expires in 30 days\./.test(mail.text) &&
    /Each link works once and expires in 30 days\./.test(mail.html || ""), mail.subject + " | " + mail.text);
  const tokKey = m ? "slpself:gmail-k4:" + m[1] : "";
  ok("…stored as slpself:<code>:<token> → the clinician, for 30 days", KV.K.get(tokKey) === gm && KV.TTL.get(tokKey) === 30 * 86400, tokKey);
  ok("…and the link is never returned to the page on production-shaped config (it proves the inbox)", !("devLink" in r.json) && !JSON.stringify(r.json).includes(m && m[1]));

  seedAcct("nocode@riverside-schools.org", EARLY);
  r = await call(R.self, "POST", "/api/slp/self", { as: "nocode@riverside-schools.org", body: { action: "send" } });
  ok("a work-email clinician with no code yet is told to finish their profile: 409", r.status === 409);
  RESEND.sent.length = 0;
  for (let i = 0; i < 3; i++) await call(R.self, "POST", "/api/slp/self", { as: "unpaid@riverside-schools.org", body: { action: "send" } });
  r = await call(R.self, "POST", "/api/slp/self", { as: "unpaid@riverside-schools.org", body: { action: "send" } });
  ok("a work email needs no approval — and the link is metered: three a day, then 429", RESEND.sent.length === 3 && r.status === 429, RESEND.sent.length + " " + r.status);

  const nw = "workonly@riverside-schools.org";
  RESEND.sent.length = 0;
  r = await call(R.self, "POST", "/api/slp/self", { as: nw, body: { action: "send" } });
  ok("a new clinician gets a link without payment", r.status === 200 && r.json.sent && RESEND.sent.length === 1);
  r = await call(R.self, "POST", "/api/slp/self", { as: nw, body: { action: "request" } });
  ok("…and cannot queue a request an approval would not honour: 409, nothing recorded",
    r.status === 409 && r.json.ok === false && !(KV.H.get("slpaccess:" + nw) || new Map()).has("requestedAt"), JSON.stringify(r.json));
  r = await call(R.approve, "POST", "/api/founders/approve", { body: { email: nw }, headers: { "x-founder-key": process.env.FOUNDER_KEY } });
  ok("…nor can the founder approve them: 409, with the reason", r.status === 409 && /after 29 Sep 2026/.test(r.json.error) && !(KV.H.get("slpaccess:" + nw) || new Map()).has("approved"), JSON.stringify(r.json));
  r = await call(R.approve, "POST", "/api/founders/approve", { body: { email: "gf@clinic.org" }, headers: { "x-founder-key": process.env.FOUNDER_KEY } });
  ok("…nor a grandfathered one, whose own Premium is free already", r.status === 409 && /before 24 Sep 2026/.test(r.json.error), JSON.stringify(r.json));
  r = await call(R.approve, "POST", "/api/founders/approve", { body: { email: gm, approved: false }, headers: { "x-founder-key": process.env.FOUNDER_KEY } });
  ok("…while undoing an approval still works for anyone", r.status === 200 && !(KV.H.get("slpaccess:" + gm) || new Map()).has("approved"), JSON.stringify(r.json));
  await call(R.approve, "POST", "/api/founders/approve", { body: { email: gm }, headers: { "x-founder-key": process.env.FOUNDER_KEY } });
  RESEND.sent.length = 0;
  mkSub("sub_workonly_self", { slp: nw, plan: "slp-self", customer: "cus_workonly" });
  KV.K.delete("slpplan-self:" + nw); KV.K.delete("slpplan:" + nw);
  await C.selfStatus(nw); // read legacy billing before the founder report
  r = await call(R.self, "POST", "/api/slp/self", { as: nw, body: { action: "send" } });
  ok("with existing billing too, the link is sent, to their own address", r.status === 200 && r.json.sent === true && RESEND.sent.length === 1 && JSON.stringify(RESEND.sent[0].to) === JSON.stringify([nw]), JSON.stringify(r.json));
}

// ═════════════════════════ POST /api/slp/invite — the parent's email, used once, kept nowhere ═════════════════════════
{
  const PARENT = "parent.one@example.com";
  const mine = (from) => KV.log.slice(from);
  const touched = (from, needle) => mine(from).some((c) => c.some((a) => String(a).toLowerCase().includes(needle.toLowerCase())));
  let from = KV.log.length, outFrom = OUT.length;
  RESEND.sent.length = 0;
  let r = await call(R.invite, "POST", "https://speaksona.com/api/slp/invite", { as: "unpaid@riverside-schools.org", body: { label: "Q.Z.", sounds: ["R"], parentEmail: PARENT } });
  const mail = RESEND.sent[0] || {};
  ok("an invite with a parent's email is created and emailed: { ok, invite, link, emailed:true }",
    r.status === 200 && r.json.ok && r.json.emailed === true && !("emailError" in r.json) && r.json.link.startsWith("https://app.speaksona.com/") && /\/join\.html\?slp=UNPAID-K4&k=UNPAIDK2&inv=/.test(r.json.link), JSON.stringify(r.json));
  ok("…ONE email, to that parent", RESEND.sent.length === 1 && JSON.stringify(mail.to) === JSON.stringify([PARENT]));
  ok("…subject \"<clinician> invited you to practice with Sona\"", mail.subject === "Sam Rivera invited you to practice with Sona", mail.subject);
  ok("…one button, and it is the join link", (mail.html.match(/<a /g) || []).length === 1 && mail.html.includes('href="' + r.json.link.replace(/&/g, "&amp;") + '"') && mail.text.includes(r.json.link));
  // One phrase for the free version everywhere (24 Sep 2026), the email too.
  ok("a parent invited by an unpaid clinician is told they have free Premium",
    [mail.text, mail.html].every(s => s.includes("Sona Premium is free for your family through your speech therapist.")));
  ok("…and the footer: one email, asked for by the clinician, address not kept",
    mail.text.includes("You're getting this one email because Sam Rivera asked Sona to send it. We didn't keep your address."));
  ok("…with NO child data at all — not even the invite's label", !/Q\.Z\./.test(mail.subject + mail.html + mail.text) && !/\b(age|sound|practice target)\b:/i.test(mail.text));
  ok("the address is NEVER written to the store (no command carries it)", !touched(from, PARENT), JSON.stringify(mine(from).filter((c) => c.some((a) => a.includes("parent")))));
  ok("…never reaches /api/lead or the email list — the only outbound call is the one send",
    OUT.slice(outFrom).every((o) => o.url === "https://api.resend.com/emails") && OUT.slice(outFrom).length === 1, JSON.stringify(OUT.slice(outFrom).map((o) => o.url)));
  const tok = r.json.invite.token;
  const data = JSON.parse(KV.K.get("inv:unpaid-k4:" + tok));
  const idx = JSON.parse(KV.H.get("inv:unpaid-k4").get(tok));
  // `games` (CHILDGAMES1, 25 Nov 2026): the game keys a therapist picked, or null; never child data
  ok("…and the invite keeps its exact shape: label, age, sounds, pos, repsPerDay, note, games, token, createdAt, expiresAt",
    Object.keys(data).sort().join() === "age,createdAt,expiresAt,games,label,note,pos,repsPerDay,sounds,token" && data.games === null && Object.keys(r.json.invite).sort().join() === Object.keys(data).sort().join(), Object.keys(data).join());
  ok("…its index row too: createdAt, expiresAt", Object.keys(idx).sort().join() === "createdAt,expiresAt");
  ok("…and the response never echoes the address", !JSON.stringify(r.json).includes(PARENT));

  // covered clinician: the Premium line
  RESEND.sent.length = 0;
  r = await call(R.invite, "POST", "/api/slp/invite", { as: "gf@clinic.org", body: { label: "B.", parentEmail: "parent.two@example.com" } });
  ok("all invited families get the same free Premium message",
    r.json.emailed === true && RESEND.sent[0]?.text.includes("Sona Premium is free for your family through your speech therapist."));

  // a refusal from the mail provider: reported, invite kept, address not logged
  RESEND.status = 422; RESEND.body = JSON.stringify({ message: "Invalid `to`: parent.three@example.com" });
  ERRS.length = 0; from = KV.log.length;
  r = await call(R.invite, "POST", "/api/slp/invite", { as: "unpaid@riverside-schools.org", body: { label: "C.", parentEmail: "parent.three@example.com" } });
  RESEND.status = 200; RESEND.body = "{}";
  ok("a failed send is reported (emailed:false + emailError) and the invite still stands",
    r.status === 200 && r.json.ok && r.json.emailed === false && typeof r.json.emailError === "string" && r.json.emailError.length > 0 && !!r.json.invite, JSON.stringify(r.json));
  ok("…and the address never reaches the log, even when the provider's refusal quotes it",
    ERRS.length > 0 && !ERRS.some((e) => e.includes("parent.three")) && !touched(from, "parent.three"), JSON.stringify(ERRS));

  // bad address: nothing half-made
  const pending = KV.H.get("inv:unpaid-k4").size;
  r = await call(R.invite, "POST", "/api/slp/invite", { as: "unpaid@riverside-schools.org", body: { label: "D.", parentEmail: "not-an-email" } });
  ok("a malformed address is a 400 BEFORE the invite exists", r.status === 400 && KV.H.get("inv:unpaid-k4").size === pending);
  r = await call(R.invite, "POST", "/api/slp/invite", { as: "unpaid@riverside-schools.org", body: { label: "E.", parentEmail: "a@" + "x".repeat(250) + ".com" } });
  ok("…so is one longer than an address can be (254)", r.status === 400);
  RESEND.sent.length = 0;
  r = await call(R.invite, "POST", "/api/slp/invite", { as: "unpaid@riverside-schools.org", body: { label: "F.", parentEmail: "" } });
  ok("no address, no email: emailed:false and no error", r.status === 200 && r.json.emailed === false && !("emailError" in r.json) && RESEND.sent.length === 0);

  // the daily limit, counted per CLINICIAN
  const day = new Date().toISOString().slice(0, 10);
  const meter = "slpinvmail:unpaid@riverside-schools.org:" + day;
  ok("the meter is keyed on the clinician and the day — never the parent", KV.K.has(meter) && ![...KV.K.keys()].some((k) => /parent\./.test(k)), [...KV.K.keys()].filter((k) => k.startsWith("slpinvmail")).join());
  KV.K.set(meter, "30");
  RESEND.sent.length = 0;
  r = await call(R.invite, "POST", "/api/slp/invite", { as: "unpaid@riverside-schools.org", body: { label: "G.", parentEmail: "parent.four@example.com" } });
  ok("the 31st parent email in a day is not sent — the invite is, and the clinician is told why",
    r.status === 200 && r.json.emailed === false && /daily limit/.test(r.json.emailError || "") && RESEND.sent.length === 0 && !!r.json.invite, JSON.stringify(r.json));

  const src = noComments(read("app/api/slp/invite/route.ts"));
  ok("the invite route never calls the lead door, the email list or a logger with the address",
    !/\/api\/lead|upsertContact|lib\/contacts|kitSubscribe|lib\/kit/.test(src) && !/console\.(log|error|warn)\([^)]*parentEmail/.test(src));
  const auth = read("lib/slpAuth.ts");
  ok("the parent sender logs no body from the provider (logBody false) — the sign-in email keeps its own",
    /"parent invite", false\)/.test(auth) && /refused the sign-in email/.test(auth));
}

// ═════════════════════════ restore-by-email and the charter count ignore the clinician's plan ═════════════════════════
{
  S.customers = [{ id: "cus_restore", email: "clinician@riverside-schools.org" }];
  mkSub("sub_restore_caseload", { customer: "cus_restore", slp: "clinician@riverside-schools.org" });
  let r = await call(R.subscription, "GET", "/api/subscription?email=clinician@riverside-schools.org");
  ok("restore-by-email does NOT unlock a device on a clinician's caseload plan", r.status === 200 && r.json.active === false, JSON.stringify(r.json));
  mkSub("sub_restore_family", { customer: "cus_restore", plan: null, tier: "charter" });
  r = await call(R.subscription, "GET", "/api/subscription?email=clinician@riverside-schools.org");
  ok("…while a family subscription on the same address still restores", r.json.active === true, JSON.stringify(r.json));
  S.subs.delete("sub_restore_family");
  mkSub("sub_restore_self", { customer: "cus_restore", slp: "clinician@riverside-schools.org", plan: "slp-self" });
  r = await call(R.subscription, "GET", "/api/subscription?email=clinician@riverside-schools.org");
  ok("…nor on a clinician's OWN Premium: that reaches their phone by the dashboard's link", r.json.active === false, JSON.stringify(r.json));
  S.subs.delete("sub_restore_self");

  const lifeEmail = "lifetime.mom@example.com";
  const beforeLife = S.calls.length;
  KV.K.set("parentlife:" + lifeEmail, JSON.stringify({ kind: "parent-lifetime", ref: "pi_life1", at: "2026-12-10T00:00:00.000Z" }));
  r = await call(R.subscription, "GET", "/api/subscription?email=Lifetime.Mom@example.com");
  ok("a recorded one-time parent purchase restores, without asking Stripe",
    r.status === 200 && r.json.active === true && r.json.kind === "once" && !S.calls.slice(beforeLife).some((c) => c[0] === "customers.list"), JSON.stringify(r.json));
  KV.K.set("parentlife:stray@example.com", "1");
  r = await call(R.subscription, "GET", "/api/subscription?email=stray@example.com");
  ok("a stray mark is not access: restore still asks Stripe and finds nothing",
    r.json.active === false && S.calls.some((c) => c[0] === "customers.list" && c[1] === "stray@example.com"), JSON.stringify(r.json));
  KV.K.delete("parentlife:" + lifeEmail);
  KV.K.delete("parentlife:stray@example.com");

  // A $27 payment link does not create a subscription, and often creates no
  // customer until the buyer is recorded by hand. Restore has to read
  // metadata access=lifetime on the customer's own email, and on paid_by
  // when the customer is the child's account and the parent types the payer.
  const payer = "payer.link@example.com", child = "child.link@example.com";
  S.customers = [
    { id: "cus_payer_link", email: payer, metadata: { access: "lifetime", paid_payment_intent: "pi_linkmeta1" } },
    { id: "cus_child_link", email: child, metadata: { access: "lifetime", paid_by: payer, paid_payment_intent: "pi_linkmeta1" } },
  ];
  let beforeMeta = S.calls.length;
  r = await call(R.subscription, "GET", "/api/subscription?email=" + encodeURIComponent(payer));
  ok("a payment-link customer with metadata access=lifetime restores, with no subscription",
    r.status === 200 && r.json.ok === true && r.json.active === true && r.json.kind === "once" &&
    !S.calls.slice(beforeMeta).some((c) => c[0] === "subscriptions.list"), JSON.stringify(r.json));
  beforeMeta = S.calls.length;
  r = await call(R.subscription, "GET", "/api/subscription?email=" + encodeURIComponent(child));
  ok("…and so does the child's account email on its own customer",
    r.status === 200 && r.json.active === true && r.json.kind === "once" &&
    !S.calls.slice(beforeMeta).some((c) => c[0] === "subscriptions.list"), JSON.stringify(r.json));
  S.customers = [
    { id: "cus_child_link", email: child, metadata: { access: "lifetime", paid_by: payer, paid_payment_intent: "pi_linkmeta1" } },
  ];
  beforeMeta = S.calls.length;
  r = await call(R.subscription, "GET", "/api/subscription?email=" + encodeURIComponent("Payer.Link@example.com"));
  ok("the payer email restores when it is only metadata paid_by on the child's customer",
    r.status === 200 && r.json.active === true && r.json.kind === "once" &&
    S.calls.slice(beforeMeta).some((c) => c[0] === "customers.search" && String(c[1]).includes(payer)), JSON.stringify(r.json));
  KV.K.set("parentlife:refunded:pi_linkmeta1", "1");
  mkSub("sub_life_comp", { customer: "cus_child_link", plan: "parent-lifetime-comp" });
  r = await call(R.subscription, "GET", "/api/subscription?email=" + encodeURIComponent(child));
  ok("a refunded payment-link purchase does not come back from that metadata, or from a complimentary subscription",
    r.status === 200 && r.json.active === false, JSON.stringify(r.json));
  S.subs.delete("sub_life_comp");
  KV.K.delete("parentlife:refunded:pi_linkmeta1");
  S.customers = [{ id: "cus_not_life", email: "nope.link@example.com", metadata: { access: "trial" } }];
  r = await call(R.subscription, "GET", "/api/subscription?email=nope.link@example.com");
  ok("other customer metadata is not lifetime access", r.status === 200 && r.json.active === false, JSON.stringify(r.json));
  KV.K.set("parentlife:refunded:pi_linkmeta1", "1");
  S.customers = [{ id: "cus_payer_link", email: payer, metadata: { access: "lifetime", paid_payment_intent: "pi_linkmeta1" } }];
  mkSub("sub_life_comp_down", { customer: "cus_payer_link", plan: "parent-lifetime-comp" });
  KV.down = true;
  r = await call(R.subscription, "GET", "/api/subscription?email=" + encodeURIComponent(payer));
  KV.down = false;
  S.subs.delete("sub_life_comp_down");
  KV.K.delete("parentlife:refunded:pi_linkmeta1");
  ok("when the purchase records don't answer, a lifetime customer is not restored — not even by a complimentary subscription",
    r.status === 503 && r.json.ok === false && r.json.active !== true && /purchase records/i.test(r.json.error || ""), JSON.stringify(r.json));
  S.customers = [
    { id: "cus_child_link", email: child, metadata: { access: "lifetime", paid_by: payer, paid_payment_intent: "pi_linkmeta1" } },
  ];
  S.searchDown = true;
  r = await call(R.subscription, "GET", "/api/subscription?email=" + encodeURIComponent(payer));
  S.searchDown = false;
  ok("when the payer search fails, Restore does not say there is no purchase",
    r.status === 503 && r.json.ok === false && r.json.active !== true, JSON.stringify(r.json));
  S.customers = [{ id: "cus_family_search", email: "family.search@example.com" }];
  mkSub("sub_family_search", { customer: "cus_family_search", plan: null, tier: "charter" });
  S.searchDown = true;
  r = await call(R.subscription, "GET", "/api/subscription?email=family.search@example.com");
  S.searchDown = false;
  S.subs.delete("sub_family_search");
  ok("a family subscription still restores when the payer search fails",
    r.status === 200 && r.json.active === true && r.json.kind === "subscription", JSON.stringify(r.json));
  S.customers = [{ id: "cus_payer_link", email: payer, metadata: { access: "lifetime", paid_payment_intent: "pi_linkmeta1" } }];
  r = await call(R.subscription, "GET", "/api/subscription?email=" + encodeURIComponent(payer), { headers: { origin: "https://speaksona.com" } });
  ok("a page still on speaksona.com may read the restore answer, and the answer is not cached",
    r.headers.get("access-control-allow-origin") === "https://speaksona.com" && r.headers.get("cache-control") === "no-store" && r.json.active === true,
    JSON.stringify({ acao: r.headers.get("access-control-allow-origin"), cache: r.headers.get("cache-control"), json: r.json }));
  r = await call(R.subscription, "GET", "/api/subscription?email=" + encodeURIComponent(payer), { headers: { origin: "https://evil.example" } });
  ok("another site cannot read the restore answer", !r.headers.get("access-control-allow-origin"), r.headers.get("access-control-allow-origin"));
  {
    const ip = { "x-real-ip": "203.0.113.50", origin: "https://www.speaksona.com" };
    let last;
    for (let i = 0; i < 9; i++) last = await call(R.subscription, "GET", "/api/subscription?email=" + encodeURIComponent(payer), { headers: ip });
    ok("the ninth check in a minute says to slow down, and a page on the old address can read that",
      last.status === 429 && /slow down/.test((last.json && last.json.error) || "") &&
      last.headers.get("access-control-allow-origin") === "https://www.speaksona.com" &&
      last.headers.get("retry-after") === "60" && last.headers.get("cache-control") === "no-store",
      JSON.stringify({ status: last.status, error: last.json && last.json.error, acao: last.headers.get("access-control-allow-origin"), retry: last.headers.get("retry-after") }));
  }
  S.down = true;
  r = await call(R.subscription, "GET", "/api/subscription?email=" + encodeURIComponent(payer));
  S.down = false;
  ok("when Stripe doesn't answer, Restore names Stripe and does not blame the internet",
    r.status === 502 && r.json.ok === false && /couldn't reach Stripe/i.test(r.json.error || "") && !/internet/i.test(r.json.error || ""), JSON.stringify(r.json));
  S.customers = [];

  CH._resetCharterMemo();
  const spots = await CH.charterSpots({ subscriptions: { search: async () => ({ data: [S.subs.get("sub_good"), S.subs.get("sub_lost")], has_more: false }) } });
  ok("a caseload subscription (no tier) is never counted as a charter spot", spots.taken === 0 && spots.source === "stripe", JSON.stringify(spots));
  CH._resetCharterMemo();
}

// ═════════════════════════ new accounts carry terms; old ones never gain it ═════════════════════════
{
  const fresh = "brand.new@riverside-schools.org";
  RESEND.sent.length = 0;
  const leadsBefore = OUT.filter((o) => o.url.endsWith("/api/lead")).length;
  let r = await call(R.request, "POST", "/api/slp/auth/request", { body: { email: fresh, name: "Robin" } });
  // 13 Nov 2026 (audit B3): a new email on the sign-in page used to be given
  // an account and a cookie on the spot, so anyone could sit in a real
  // clinician's future account. The inbox comes first now, on every door.
  // 16 Nov 2026 (Travis: "I want every email to go to high level"): the lead
  // goes as soon as the link is sent, still with no account and no cookie.
  ok("a NEW email on the sign-in page gets the link and one lead: no account, no cookie",
    r.status === 200 && r.json.signedIn === false && r.json.sent === true && !r.cookie && !KV.K.has("slpacct:" + fresh) &&
    OUT.filter((o) => o.url.endsWith("/api/lead")).length === leadsBefore + 1 && KV.K.has("slpcrm:" + fresh), JSON.stringify(r));
  const freshMail = RESEND.sent.at(-1) || {};
  ok("…and the caller's own name never greets anyone (\"Hi,\", not \"Hi Robin,\")",
    /^Hi,\n/.test(freshMail.text || "") && !/Robin/.test((freshMail.text || "") + (freshMail.html || "")), JSON.stringify(freshMail.text));
  const freshLink = (freshMail.text || "").match(/https:\/\/sona\.test\.invalid(\/api\/slp\/auth\/verify\?token=[\w-]+)/)?.[1] || "/api/slp/auth/verify";
  {
    const sentBefore = RESEND.sent.length;
    let last;
    for (let i = 0; i < 21; i++) {
      last = await call(R.request, "POST", "/api/slp/auth/request", { headers: { "x-real-ip": "203.0.113.77" }, body: { email: "loop" + i + "@victims.example" } });
    }
    ok("one address can ask for 20 sign-in emails an hour, whatever emails it names; the 21st is refused (audit B2)",
      last.status === 429 && RESEND.sent.length - sentBefore === 20, String(last.status));
  }
  r = await call(R.verify, "POST", freshLink);
  let a = JSON.parse(KV.K.get("slpacct:" + fresh) || "{}");
  ok("a new verified account receives the free therapist terms",
    (r.cookie || "").includes("slp_session=") && a.terms === C.FREE_THERAPIST_TERMS && a.name === "", JSON.stringify(a));
  const freeMail = mail => mail.subject === "Your Sona sign-in link" &&
    [mail.html, mail.text].every(s => s.includes("Free for you and every family you work with.") && !/trial|Sona Pro|checkout|\$/.test(s));
  ok("new clinician sign-in emails promise free access in both formats", freeMail(freshMail));
  seedAcct("ready.check@clinic.org", { terms: false, code: "ready-k4", familyKey: "READYK23" });
  await call(R.request, "POST", "/api/slp/auth/request", { body: { email: "ready.check@clinic.org" } });
  const welcome = RESEND.sent.at(-1) || {};
  ok("existing clinicians receive the same free access promise", freeMail(welcome));
  ok("…nor does the own-phone email's \"one phone\", in the route or its sender",
    !/one phone/i.test(noComments(read("app/api/slp/self/route.ts"))) &&
    !/one phone/i.test(noComments(read("lib/slpAuth.ts").slice(read("lib/slpAuth.ts").indexOf("export async function sendSelfLinkEmail")))));
  ok("…still after the CRM stamp rewrites it", !!a.crmAt && a.terms === C.FREE_THERAPIST_TERMS);

  seedAcct("veteran@clinic.org", { terms: false, code: "vet-k4", familyKey: "VETKEY23" });
  r = await call(R.request, "POST", "/api/slp/auth/request", { body: { email: "veteran@clinic.org", name: "Mallory <b>" } });
  a = JSON.parse(KV.K.get("slpacct:veteran@clinic.org"));
  ok("an EXISTING account signing in again never gains terms — it stays grandfathered", !("terms" in a) && a.code === "vet-k4" && C.grandfathered(a), JSON.stringify(a));
  const vetMail = RESEND.sent.at(-1) || {};
  ok("…and its email greets it by the account's own name, never one a signed-out caller sent (audit B2)",
    /^Hi Sam Rivera,\n/.test(vetMail.text || "") && !/Mallory/.test((vetMail.text || "") + (vetMail.html || "")) && a.name === "Sam Rivera", JSON.stringify(vetMail.text));

  const setsBefore = KV.log.filter((c) => c[0] === "SET" && c[1] === "slpacct:outage@clinic.org").length;
  seedAcct("outage@clinic.org", { terms: false, code: "out-k4", familyKey: "OUTKEY23" });
  const realFetch = globalThis.fetch;
  globalThis.fetch = async (url, init) => {
    if (String(url) === KV_URL && JSON.parse(init.body)[0] === "GET" && JSON.parse(init.body)[1] === "slpacct:outage@clinic.org") { KV.log.push(["GET(down)"]); return new Response("{}", { status: 503 }); }
    return realFetch(url, init);
  };
  r = await call(R.request, "POST", "/api/slp/auth/request", { body: { email: "outage@clinic.org" } });
  globalThis.fetch = realFetch;
  a = JSON.parse(KV.K.get("slpacct:outage@clinic.org"));
  ok("a store blip on sign-in never rewrites an existing account as new (it would erase the grandfathering)",
    r.json.signedIn === false && !("terms" in a) && a.code === "out-k4" &&
    KV.log.filter((c) => c[0] === "SET" && c[1] === "slpacct:outage@clinic.org").length === setsBefore, JSON.stringify(a));

  const tok = "verify-token-123";
  KV.K.set("slptok:" + A.hashToken(tok), "via.link@riverside-schools.org");
  // SCANSAFE1 (25 Nov 2026): a school's link scanner opens every link with a
  // GET. The GET is a page with a Sign in button, and spends nothing.
  {
    const g = await call(R.verify, "GET", "/api/slp/auth/verify?token=" + tok);
    ok("opening the sign-in link shows a Sign in button and spends nothing (a link scanner can't use it up)",
      g.status === 200 && !g.cookie && /<form method="post" action="\/api\/slp\/auth\/verify\?token=verify-token-123"/.test(g.text) &&
      />Sign in<\/button>/.test(g.text) && KV.K.has("slptok:" + A.hashToken(tok)) && !KV.K.has("slpacct:via.link@riverside-schools.org") &&
      g.headers.get("cache-control") === "no-store" && g.headers.get("referrer-policy") === "same-origin", g.status + " " + g.text.slice(0, 200));
    const g2 = await call(R.verify, "GET", "/api/slp/auth/verify?token=" + tok);
    ok("…opened twice, still nothing spent", g2.status === 200 && KV.K.has("slptok:" + A.hashToken(tok)));
    const dead = await call(R.verify, "GET", "/api/slp/auth/verify?token=no-such-link");
    ok("…a link already spent or expired goes straight to the sign-in page saying so, with no button", dead.status === 302 && /\/slp-login\.html\?err=expired$/.test(dead.location || ""), dead.status + " " + dead.location);
    const foreign = await call(R.verify, "POST", "/api/slp/auth/verify?token=" + tok, { headers: { origin: "https://evil.example" } });
    ok("…another site's form can't press Sign in", !foreign.cookie && KV.K.has("slptok:" + A.hashToken(tok)), foreign.status + " " + foreign.location);
  }
  r = await call(R.verify, "POST", "/api/slp/auth/verify?token=" + tok);
  a = JSON.parse(KV.K.get("slpacct:via.link@riverside-schools.org") || "{}");
  ok("a new account goes directly to its free dashboard", /\/slp\.html$/.test(r.location || "") && a.terms === C.FREE_THERAPIST_TERMS, JSON.stringify(a));
  KV.K.set("slptok:" + A.hashToken(tok + "2"), "veteran@clinic.org");
  await call(R.verify, "POST", "/api/slp/auth/verify?token=" + tok + "2");
  ok("…and an existing one verified again does not", !("terms" in JSON.parse(KV.K.get("slpacct:veteran@clinic.org"))));

  r = await call(R.account, "POST", "/api/slp/account", { as: "veteran@clinic.org", body: { name: "Vera" } });
  a = JSON.parse(KV.K.get("slpacct:veteran@clinic.org"));
  ok("a profile save rewrites the account whole — and a grandfathered one stays without terms", r.status === 200 && a.name === "Vera" && !("terms" in a) && a.code === "vet-k4", JSON.stringify(a));
  // 24 Sep 2026: the dashboard replaces its account with this answer after
  // every save, key rotation and first-time setup, and the own-phone card
  // names the inbox its link goes to — so the answer carries the email, as
  // GET and /api/slp/auth/me already did.
  ok("…and its answer carries the signed-in email (the dashboard shows it)", r.json.email === "veteran@clinic.org", JSON.stringify(r.json));
  r = await call(R.account, "POST", "/api/slp/account", { as: "veteran@clinic.org", body: { rotateKey: true } });
  ok("…after a key rotation too", r.status === 200 && r.json.email === "veteran@clinic.org" && r.json.familyKey && r.json.familyKey !== "VETKEY23", JSON.stringify(r.json));
  const legacyEmail = "legacy-link@example.org", legacyKey = "slpacct:" + legacyEmail;
  const legacy = seedAcct(legacyEmail, { code: "legacy-a2", terms: false, name: "Legacy" });
  const repair = { ensureFamilyKey: true, name: "Other name", rotateKey: true };
  const anonymous = await call(R.account, "POST", "/api/slp/account", { body: repair });
  const foreignRepair = await call(R.account, "POST", "/api/slp/account", { as: legacyEmail, body: repair, headers: { origin: "https://elsewhere.example" } });
  ok("preparing a missing family key requires a clinician session from the dashboard",
    anonymous.status === 401 && foreignRepair.status === 403 && KV.K.get(legacyKey) === JSON.stringify(legacy));
  const firstRepair = await call(R.account, "POST", "/api/slp/account", { as: legacyEmail, body: repair });
  const repaired = JSON.parse(KV.K.get(legacyKey));
  ok("preparing a missing link key changes only that field on a legacy account",
    firstRepair.status === 200 && Boolean(firstRepair.json.familyKey) && firstRepair.json.code === legacy.code &&
    JSON.stringify(repaired) === JSON.stringify({ ...legacy, familyKey: firstRepair.json.familyKey }));
  const repeated = await call(R.account, "POST", "/api/slp/account", { as: legacyEmail, body: repair });
  ok("preparing a link twice reuses that existing key, even if rotation is also requested",
    repeated.status === 200 && repeated.json.familyKey === firstRepair.json.familyKey && KV.K.get(legacyKey) === JSON.stringify(repaired));
  const missingAcct = await call(R.account, "POST", "/api/slp/account", { as: "absent-link@example.org", body: repair });
  ok("preparing a link cannot recreate a removed account", missingAcct.status === 409 && !KV.K.has("slpacct:absent-link@example.org"));
  r = await call(R.account, "POST", "/api/slp/account", { as: "ghost@riverside-schools.org", body: { name: "Gus" } });
  a = JSON.parse(KV.K.get("slpacct:ghost@riverside-schools.org") || "{}");
  ok("an account the profile route has to CREATE carries terms", r.status === 200 && a.terms === C.FREE_THERAPIST_TERMS, JSON.stringify(a));
  seedAcct("early.saver@riverside-schools.org", { ...EARLY, code: "es-k4", familyKey: "ESKEY234" });
  await call(R.account, "POST", "/api/slp/account", { as: "early.saver@riverside-schools.org", body: { name: "Eli" } });
  await call(R.request, "POST", "/api/slp/auth/request", { body: { email: "early.saver@riverside-schools.org" } });
  ok("…and a 24–29 Sep account keeps ITS stamp through a profile save and a sign-in (never moved to the new terms)",
    JSON.parse(KV.K.get("slpacct:early.saver@riverside-schools.org")).terms === "caseload-2026-09", KV.K.get("slpacct:early.saver@riverside-schools.org"));
  const n0 = KV.log.filter((c) => c[0] === "SET" && c[1] === "slpacct:veteran@clinic.org").length;
  KV.down = true;
  r = await call(R.account, "POST", "/api/slp/account", { as: "veteran@clinic.org", body: { name: "Blip" } });
  KV.down = false;
  ok("…and when the store cannot be read, the profile route refuses (503) rather than writing a blank account",
    r.status === 503 && KV.log.filter((c) => c[0] === "SET" && c[1] === "slpacct:veteran@clinic.org").length === n0);

  // every place an slpacct is SET from a fresh object stamps terms
  // …and the sign-in request route makes none at all (13 Nov 2026): no
  // account, no session, whatever the email.
  const reqSrc = noComments(read("app/api/slp/auth/request/route.ts"));
  ok("the sign-in request route never writes an account or signs a session",
    !/"SET", "slpacct:/.test(reqSrc) && !/signSession|sessionCookie/.test(reqSrc) && !/PRO_TERMS/.test(reqSrc));
  // The verify route's account-making moved to lib/slpSignIn (16 Nov 2026),
  // shared with the emailed code.
  for (const f of ["lib/slpSignIn.ts", "app/api/slp/account/route.ts"]) {
    ok(`${f} stamps FREE_THERAPIST_TERMS on every new account`, /import \{[^}]*FREE_THERAPIST_TERMS[^}]*\} from "@\/lib\/caseload"/.test(read(f)) &&
      /terms: FREE_THERAPIST_TERMS,|\.terms = FREE_THERAPIST_TERMS/.test(read(f)) && !/CASELOAD_TERMS|FREE_DASHBOARD_TERMS/.test(noComments(read(f))));
  }
  // App Review has special sign-in, never special access.
  const signIn = noComments(read("lib/slpSignIn.ts"));
  const openSrc = noComments(read("lib/caseload.ts"));
  const openFn = openSrc.slice(openSrc.indexOf("export async function dashboardOpen"), openSrc.indexOf("export async function activateFromSession"));
  ok("dashboard access is account-based for all signups including App Review, with no special payload flag",
    /readAcct\(email,/.test(openFn) && !/reviewEmail|proStatus|clinicStatus/.test(openFn) &&
    !/source === "app-review"|\.source === /.test(signIn + openFn) && !/freeDashboard|appReview/.test(signIn));
}

// ═════════════════════════ clinician signup details ═════════════════════════
{
  const signup = (body) => call(R.request, "POST", "/api/slp/auth/request", { body });
  const stored = (email) => JSON.parse(KV.K.get("slpacct:" + email) || "{}");
  // Since 13 Nov 2026 an account is made only by its emailed link, so each
  // sign-up here opens the link it was sent; role and setting ride on the
  // homepage's link (its "trial" door), the only door that asks for them.
  const openLatest = () => {
    const link = (RESEND.sent.at(-1)?.text || "").match(/https:\/\/sona\.test\.invalid(\/api\/slp\/auth\/verify\?token=[\w-]+)/)?.[1];
    return call(R.verify, "POST", link || "/api/slp/auth/verify");
  };
  const signupCalls = OUT.length;
  for (const [clinicianRole, workSetting] of [["slp", "clinic"], ["slpa", "school"]]) {
    const email = "setting." + workSetting + "@example.org";
    const r = await signup({
      flow: "trial", email, clinicianRole, workSetting, childName: "NotAccountData",
      attrib: { utm_source: "clinic-post", clinicianRole: "NotAccountData", workSetting: "NotAccountData", childName: "NotAccountData" },
    });
    const v = await openLatest();
    const account = stored(email);
    // 17 Nov 2026: the free-dashboard door still carries the details, and
    // makes a free account like every other signup path.
    ok("new signup saves " + clinicianRole + " and " + workSetting + " on its account once the link is opened (on Sona Pro's terms)",
      r.status === 200 && r.json.signedIn === false && (v.cookie || "").includes("slp_session=") &&
      account.clinicianRole === clinicianRole && account.workSetting === workSetting && account.terms === C.FREE_THERAPIST_TERMS &&
      account.clinic === "" && !!account.crmAt && !("childName" in account), JSON.stringify(account));
  }
  ok("signup keeps role, setting and injected data out of email and lead services",
    OUT.slice(signupCalls).filter((o) => o.url.endsWith("/api/lead")).length === 2 &&
    !/clinicianRole|workSetting|NotAccountData/.test(JSON.stringify(OUT.slice(signupCalls))));

  const oldEmail = "old.setting@example.org";
  seedAcct(oldEmail, { terms: false, code: "legacy-setting", familyKey: "OLDKEY23" });
  KV.K.set("slpacct:" + oldEmail, JSON.stringify({ ...stored(oldEmail), workSetting: "other" }));
  const repeat = await signup({ email: "setting.clinic@example.org", clinicianRole: "slpa", workSetting: "school" });
  const legacy = await signup({ email: oldEmail, clinicianRole: "slpa", workSetting: "school" });
  ok("signed-out sign-in cannot replace signup details on existing or older accounts",
    repeat.status === 200 && repeat.json.signedIn === false &&
    stored("setting.clinic@example.org").clinicianRole === "slp" && stored("setting.clinic@example.org").workSetting === "clinic" &&
    legacy.status === 200 && legacy.json.signedIn === false && !("clinicianRole" in stored(oldEmail)) &&
    stored(oldEmail).workSetting === "other" && stored(oldEmail).code === "legacy-setting" && C.grandfathered(stored(oldEmail)));

  const omittedEmail = "setting.omitted@example.org";
  const legacyClient = await signup({ email: omittedEmail, clinicianRole: "slp", workSetting: "clinic" });
  const noAccountYet = !KV.K.has("slpacct:" + omittedEmail);
  const legacyOpened = await openLatest();
  ok("the sign-in page's sign-up (no flow) makes its Pro account only from the emailed link, with no role or setting",
    legacyClient.status === 200 && legacyClient.json.signedIn === false && !legacyClient.cookie && noAccountYet &&
    (legacyOpened.cookie || "").includes("slp_session=") && stored(omittedEmail).terms === C.FREE_THERAPIST_TERMS &&
    !("workSetting" in stored(omittedEmail)) && !("clinicianRole" in stored(omittedEmail)));

  const invalid = [
    { workSetting: "other" }, { workSetting: ["school"] }, { workSetting: null },
    { clinicianRole: "parent" }, { clinicianRole: ["slpa"] }, { clinicianRole: null },
  ];
  for (const [i, details] of invalid.entries()) {
    const before = [OUT.length, KV.log.length];
    const email = "setting.invalid" + i + "@example.org";
    const r = await signup({ email, ...details });
    ok("invalid clinician signup detail is refused before account or email side effects (" + i + ")",
      r.status === 400 && r.json.ok === false && !KV.K.has("slpacct:" + email) &&
      OUT.length === before[0] && KV.log.length === before[1], JSON.stringify(r));
  }

  const school = "setting.school@example.org";
  const saved = await call(R.account, "POST", "/api/slp/account", { as: school, body: { name: "Robin", clinic: "Maple District" } });
  ok("saving the clinician's organization and name keeps their signup details",
    saved.status === 200 && stored(school).clinic === "Maple District" &&
    stored(school).workSetting === "school" && stored(school).clinicianRole === "slpa", JSON.stringify(stored(school)));

  const rows = Object.fromEntries((await F.readClinicians()).map((c) => [c.email, c]));
  ok("the founder sees both signup details and older Other settings",
    rows[school]?.workSetting === "school" && rows[school]?.clinicianRole === "slpa" &&
    rows[oldEmail]?.workSetting === "other" && rows[oldEmail]?.clinicianRole === "" &&
    rows[omittedEmail]?.workSetting === "" && rows[omittedEmail]?.clinicianRole === "");
}

// Current and cached signup paths all open the same free dashboard.
{
  const kv = async (cmd) => kvExec(cmd);
  const email = "dashboard.trial@example.org";
  const key = "slpacct:" + email;
  const signup = (body) => call(R.request, "POST", "/api/slp/auth/request", { body: {
    flow: "trial", email, clinicianRole: "slpa", workSetting: "school",
    attrib: { utm_campaign: "trial", workSetting: "NotAccountData" }, ...body,
  } });
  const before = OUT.length;
  const r = await signup({});
  const latestLink = () => {
    const mail = RESEND.sent.at(-1);
    const link = (mail?.text || "").match(/https:\/\/sona\.test\.invalid\/api\/slp\/auth\/verify\?token=[\w-]+/)?.[0];
    return link ? new URL(link).pathname + new URL(link).search : "/api/slp/auth/verify";
  };
  const linkPath = latestLink();
  ok("the plans page's signup sends a sign-in link with no account or session before verification, and the lead at once",
    r.status === 200 && r.json.sent === true && r.json.signedIn === false && !r.cookie && linkPath.includes("?token=") && !KV.K.has(key) &&
    OUT.slice(before).filter((o) => o.url.endsWith("/api/lead")).length === 1);
  const mail = RESEND.sent.at(-1) || {};
  const words = (mail.html || "") + (mail.text || "");
  ok("a legacy trial request also gets the free message with sign-in retry",
    mail.subject === "Your Sona sign-in link" && /Free for you and every family you work with\./.test(mail.text || "") && !/trial|checkout|Sona Pro/i.test(words) &&
    /sona\.test\.invalid\/slp-login\.html/.test(mail.text || "") && !/again at speaksona\.com and/.test(words), JSON.stringify([mail.subject, mail.text]));
  const verified = await call(R.verify, "POST", linkPath);
  const account = JSON.parse(KV.K.get(key) || "{}");
  ok("opening the link saves clinician details and opens the dashboard directly",
    verified.status >= 300 && verified.status < 400 && verified.cookie?.includes("slp_session=") &&
    /\/slp\.html$/.test(verified.location || "") && account.terms === C.FREE_THERAPIST_TERMS && !("freeDashboard" in account) &&
    account.clinicianRole === "slpa" && account.workSetting === "school" && !!account.crmAt, JSON.stringify(account));
  ok("…and the lead reaches the list once, with attribution and no account fields",
    OUT.slice(before).filter((o) => o.url.endsWith("/api/lead")).length === 1 &&
    OUT.slice(before).some((o) => o.url.endsWith("/api/lead") && o.body.utm_campaign === "trial") &&
    !/workSetting|clinicianRole|NotAccountData/.test(JSON.stringify(OUT.slice(before))));
  const replay = await call(R.verify, "POST", linkPath);
  ok("the same email link cannot sign in again", !replay.cookie && /err=expired/.test(replay.location || ""));

  const dashboard = await call(R.plan, "GET", "/api/slp/plan", { as: email });
  const roster = await call(R.roster, "GET", "/api/slp", { as: email });
  ok("the dashboard and roster are available immediately",
    dashboard.json?.dashboard?.open && dashboard.json?.active && !dashboard.json?.pro?.offer && !dashboard.json?.clinic?.offer &&
    roster.status === 200 && !roster.json.needPlan, JSON.stringify([dashboard.json, roster.json]));
  const sharing = await call(R.account, "POST", "/api/slp/account", { as: email, body: { name: "Jamie" } });
  const invite = await call(R.invite, "POST", "/api/slp/invite", { as: email, body: { label: "AB", age: 6, sounds: ["S"], pos: "i" } });
  ok("profile and family invitation work immediately", sharing.status === 200 && invite.status === 200 && invite.json.ok, JSON.stringify(invite.json));

  const cached = "dashboard.cached@example.org";
  await call(R.request, "POST", "/api/slp/auth/request", { body: { flow: "free-dashboard", email: cached } });
  await call(R.verify, "POST", latestLink());
  ok("a page cached before 17 Nov (its old free-dashboard door) makes the same free account",
    JSON.parse(KV.K.get("slpacct:" + cached) || "{}").terms === C.FREE_THERAPIST_TERMS && (await C.dashboardOpen(cached, { kv, stripe: client })) === true);

  // the plans page's form carries where the visitor came from
  const trialEmail = "trial.door@example.org";
  const tr = await call(R.request, "POST", "/api/slp/auth/request", { body: { flow: "trial", email: trialEmail, source: "plans", attrib: { utm_source: "fb" } } });
  const trialMail = RESEND.sent.at(-1) || {};
  ok("the trial form (flow \"trial\") sends \"Your Sona sign-in link\", and makes no account yet",
    tr.status === 200 && tr.json.sent === true && !tr.cookie && !KV.K.has("slpacct:" + trialEmail) && trialMail.subject === "Your Sona sign-in link", JSON.stringify(tr.json));
  await call(R.verify, "POST", latestLink());
  const trialAcct = JSON.parse(KV.K.get("slpacct:" + trialEmail) || "{}");
  ok("…and makes a free account carrying its source",
    trialAcct.terms === C.FREE_THERAPIST_TERMS && trialAcct.source === "plans" && !("freeDashboard" in trialAcct) &&
    (await C.dashboardOpen(trialEmail, { kv, stripe: client })) === true, JSON.stringify(trialAcct));

  // a forged App Review source never bypasses normal verification
  const forger = "forged.review@example.org";
  await call(R.request, "POST", "/api/slp/auth/request", { body: { flow: "free-dashboard", email: forger, source: "app-review" } });
  await call(R.verify, "POST", latestLink());
  const forged = JSON.parse(KV.K.get("slpacct:" + forger) || "{}");
  ok("a caller who sends source \"app-review\" gets an ordinary free account (App Review is keyed on its address, never on a flag)",
    forged.terms === C.FREE_THERAPIST_TERMS && !("freeDashboard" in forged) && (await C.dashboardOpen(forger, { kv, stripe: client })) === true, JSON.stringify(forged));

  // A returning Pro-era account keeps its original stamp.
  const returningEmail = "dashboard.returning@example.org";
  const returningKey = "slpacct:" + returningEmail;
  const original = seedAcct(returningEmail, { terms: C.PRO_TERMS, code: "returning-k4", familyKey: "RETKEY23" });
  const opted = await signup({ email: returningEmail });
  const returning = await call(R.verify, "POST", latestLink());
  ok("a returning Pro account retains its terms and gets immediate access",
    opted.json.sent && returning.cookie?.includes("slp_session=") && /\/slp\.html$/.test(returning.location || "") &&
    JSON.stringify(JSON.parse(KV.K.get(returningKey))) === JSON.stringify(original) &&
    (await C.dashboardOpen(returningEmail, { kv, stripe: client })) === true, KV.K.get(returningKey));

  const fd = "kept.free@example.org", optedIn = "kept.optin@example.org";
  seedAcct(fd, { terms: C.FREE_DASHBOARD_TERMS, code: "keptfree-k4", familyKey: "KEPTKEY2" });
  seedAcct(optedIn, { terms: C.PRO_TERMS, code: "keptopt-k4", familyKey: "KEPTKEY3" });
  KV.K.set("slpacct:" + optedIn, JSON.stringify({ ...JSON.parse(KV.K.get("slpacct:" + optedIn)), freeDashboard: true }));
  for (const who of [fd, optedIn]) {
    const plan = await call(R.plan, "GET", "/api/slp/plan", { as: who });
    const rost = await call(R.roster, "GET", "/api/slp", { as: who });
    ok("both existing signup variants keep full access without a trial " + who,
      plan.json?.dashboard?.open && !plan.json?.pro?.offer && !plan.json?.clinic?.offer &&
      rost.status === 200 && !rost.json.needPlan, JSON.stringify([plan.json, rost.status]));
    await signup({ email: who });
    await call(R.verify, "POST", latestLink());
    await call(R.account, "POST", "/api/slp/account", { as: who, body: { name: "Robin" } });
  }
  const fdAfter = JSON.parse(KV.K.get("slpacct:" + fd)), optAfter = JSON.parse(KV.K.get("slpacct:" + optedIn));
  ok("…and a sign-in or a profile save changes neither stamp nor flag (nothing backfilled, nothing taken away), and both open",
    fdAfter.terms === C.FREE_DASHBOARD_TERMS && optAfter.terms === C.PRO_TERMS && optAfter.freeDashboard === true && optAfter.name === "Robin" &&
    (await C.dashboardOpen(fd, { kv, stripe: client })) === true && (await C.dashboardOpen(optedIn, { kv, stripe: client })) === true, JSON.stringify([fdAfter, optAfter]));
  const fdRemove = await call(R.child, "DELETE", "/api/slp/child", { as: fd, body: { childId: "gone1" } });
  ok("…while removing a child still works, paid or not", fdRemove.status !== 402, fdRemove.status);

  // EMAIL ONLY (Travis, 14 Nov 2026: the form asks for an email and nothing
  // else). The link still proves the inbox first, and the account holds no
  // role or work setting it was never told.
  const onlyEmail = "dashboard.emailonly@example.org";
  const lean = await call(R.request, "POST", "/api/slp/auth/request", { body: { flow: "trial", email: onlyEmail } });
  ok("an email-only sign-up sends its link with no account or session yet",
    lean.status === 200 && lean.json.sent === true && lean.json.signedIn === false && !lean.cookie && !KV.K.has("slpacct:" + onlyEmail));
  const leanVerified = await call(R.verify, "POST", latestLink());
  const leanAccount = JSON.parse(KV.K.get("slpacct:" + onlyEmail) || "{}");
  ok("…and opening it makes a Sona Pro-terms account with no role or work setting",
    leanVerified.cookie?.includes("slp_session=") && leanAccount.terms === C.FREE_THERAPIST_TERMS &&
    !("clinicianRole" in leanAccount) && !("workSetting" in leanAccount), JSON.stringify(leanAccount));
  for (const bad of [{ clinicianRole: "parent" }, { workSetting: "other" }, { clinicianRole: null }, { flow: "free" }]) {
    const refused = await call(R.request, "POST", "/api/slp/auth/request", { body: { flow: "trial", email: "bad.choice@example.org", ...bad } });
    ok("a sign-up that sends a role, setting or door must send a real one: " + JSON.stringify(bad),
      refused.status === 400 && !KV.K.has("slpacct:bad.choice@example.org"), JSON.stringify(refused.json));
  }

  RESEND.status = 502;
  const failedEmail = "free.refused@example.org";
  const failed = await signup({ email: failedEmail });
  RESEND.status = 200;
  ok("a refused sign-up email creates no account, session or verified lead",
    failed.status === 200 && failed.json.sent === false && !failed.cookie && !KV.K.has("slpacct:" + failedEmail) &&
    !OUT.some((o) => o.url.endsWith("/api/lead") && o.body.email === failedEmail));
  const sic = noComments(read("lib/slpSignIn.ts"));
  ok("the legacy dashboard flag is unnecessary: no FREE_DASHBOARD_TERMS stamp and no freeDashboard flag written anywhere in the sign-in",
    !/FREE_DASHBOARD_TERMS|freeDashboard|appReview/.test(sic));
}

// ═════════════════════════ sessions from before the inbox was proved ═════════════════════════
// Audit B3 and B9 (13 Nov 2026). Until then a new email on the sign-in page
// was signed in on the spot: a stranger could hold a cookie for a real
// clinician's address, and a stateless cookie could never be taken back. The
// owner's first sign-in by the emailed link now ends every older session;
// and a family's enrolment ticket is never a session.
{
  const victim = "squatted@riverside-schools.org";
  const original = seedAcct(victim, { terms: C.PRO_TERMS, code: "squat-k4", familyKey: "SQUATKY3" });
  const cookieOf = (setCookie) => (setCookie || "").split(";")[0];
  const squat = "slp_session=" + encodeURIComponent(A.signSession({ email: victim, code: "", iat: Date.now() - 86400000, exp: Date.now() + 86400000 }));
  const asCookie = (cookie, route, method, url, body) => call(route, method, url, { headers: { cookie }, body });
  let r = await asCookie(squat, R.account, "GET", "/api/slp/account");
  ok("an older session works until the owner proves the inbox (nothing tells the two apart before then)", r.status === 200 && r.json.email === victim);

  await call(R.request, "POST", "/api/slp/auth/request", { body: { email: victim } });
  const link = (RESEND.sent.at(-1)?.text || "").match(/https:\/\/sona\.test\.invalid(\/api\/slp\/auth\/verify\?token=[\w-]+)/)?.[1];
  const first = await call(R.verify, "POST", link || "/api/slp/auth/verify");
  const owner = cookieOf(first.cookie);
  ok("the owner's emailed link signs them in and marks when sessions start counting",
    owner.startsWith("slp_session=") && Number(KV.K.get("slpsessfrom:" + victim)) > 0);
  // (the sign-in request's own CRM catch-up adds crmAt, as for any account the CRM never heard of)
  const { crmAt: _crmAt, ...afterVerify } = JSON.parse(KV.K.get("slpacct:" + victim));
  ok("…without rewriting the account (its terms, code and family key stay exactly as they were)",
    JSON.stringify(afterVerify) === JSON.stringify(original), KV.K.get("slpacct:" + victim));

  r = await asCookie(squat, R.account, "GET", "/api/slp/account");
  const renew = await asCookie(squat, R.account, "POST", "/api/slp/account", { name: "Squatter" });
  const roster = await asCookie(squat, R.roster, "GET", "/api/slp");
  ok("…and from then the older session opens nothing, and cannot renew itself with a profile save",
    r.status === 401 && renew.status === 401 && !renew.cookie && roster.status === 401 &&
    JSON.parse(KV.K.get("slpacct:" + victim)).name !== "Squatter", JSON.stringify([r.status, renew.status, roster.status]));
  r = await asCookie(owner, R.account, "GET", "/api/slp/account");
  ok("the owner's own session works", r.status === 200 && r.json.code === "squat-k4");

  await call(R.request, "POST", "/api/slp/auth/request", { body: { email: victim } });
  const link2 = (RESEND.sent.at(-1)?.text || "").match(/https:\/\/sona\.test\.invalid(\/api\/slp\/auth\/verify\?token=[\w-]+)/)?.[1];
  const mark = KV.K.get("slpsessfrom:" + victim);
  const second = await call(R.verify, "POST", link2 || "/api/slp/auth/verify");
  const a1 = await asCookie(owner, R.account, "GET", "/api/slp/account");
  const a2 = await asCookie(cookieOf(second.cookie), R.account, "GET", "/api/slp/account");
  ok("a later sign-in on a second device never logs the first one out", KV.K.get("slpsessfrom:" + victim) === mark && a1.status === 200 && a2.status === 200);

  KV.down = true;
  r = await asCookie(owner, R.account, "GET", "/api/slp/account");
  KV.down = false;
  ok("a store that does not answer never signs a clinician out", r.status === 200);

  const ticket = "slp_session=" + encodeURIComponent(A.signTicket("squat-k4", 400, "kid1"));
  ok("a family's enrolment ticket is never a clinician's session (audit B9)",
    A.verifySession(A.signTicket("squat-k4", 400, "kid1")) === null &&
    A.verifySession(A.signSession({ code: "", exp: Date.now() + 60000 })) === null &&
    (await asCookie(ticket, R.account, "GET", "/api/slp/account")).status === 401 &&
    (await asCookie(ticket, R.account, "POST", "/api/slp/account", { name: "x" })).status === 401 && !KV.K.has("slpacct:undefined"));
}

// ═════════════════════════ the family success page refuses a clinician's receipt ═════════════════════════
{
  let r = await call(R.session, "GET", "/api/checkout/session?id=cs_test_goodcheckout001");
  ok("the session read-back names the plan: \"slp-caseload\" for a clinician's", r.status === 200 && r.json.plan === "slp-caseload", JSON.stringify(r.json));
  r = await call(R.session, "GET", "/api/checkout/session?id=cs_test_familypurchase1");
  ok("…and null for a family's", r.json.plan === null, JSON.stringify(r.json));
  const page = read("app/subscribe/success/page.tsx");
  const lit = (/const CASELOAD_PLAN_ID = "([^"]+)"/.exec(page) || [])[1];
  const litSelf = (/const SELF_PLAN_ID = "([^"]+)"/.exec(page) || [])[1];
  const litPro = (/const PRO_PLAN_ID = "([^"]+)"/.exec(page) || [])[1];
  const litClinic = (/const CLINIC_PLAN_ID = "([^"]+)"/.exec(page) || [])[1];
  ok("the success page's copies of all four plan ids match lib/caseload (it cannot import a server module)",
    lit === C.CASELOAD_PLAN && litSelf === C.SELF_PLAN && litPro === C.PRO_PLAN && litClinic === C.CLINIC_PLAN, lit + " " + litSelf + " " + litPro + " " + litClinic);
  const branch = page.indexOf("if (j.plan === CASELOAD_PLAN_ID || j.plan === SELF_PLAN_ID || j.plan === PRO_PLAN_ID || j.plan === CLINIC_PLAN_ID)");
  // The hand-off code is gone altogether (2 Oct 2026: setup takes no move-in
  // code, so a web buyer restores by email in the app), so "before the code"
  // became "there is no code to mint".
  ok("…and it refuses ALL FOUR before anything is granted: no sona.sub.v1, no purchase event, and no hand-off code at all",
    branch > 0 && branch < page.indexOf("localStorage.setItem(") && !page.includes("/api/pair") && branch < page.indexOf("purchase completed") &&
    /if \(j\.plan === CASELOAD_PLAN_ID \|\| j\.plan === SELF_PLAN_ID \|\| j\.plan === PRO_PLAN_ID \|\| j\.plan === CLINIC_PLAN_ID\) \{\s*setCaseload\(true\);\s*return;\s*\}/.test(page), String(branch));
  r = await call(R.session, "GET", "/api/checkout/session?id=cs_test_lockedprotrial1");
  ok("…and the read-back names \"slp-pro\" for Sona Pro", r.json.plan === "slp-pro", JSON.stringify(r.json));
  r = await call(R.famPortal, "POST", "/api/portal", { body: { session_id: "cs_test_lockedprotrial1" } });
  ok("…and the FAMILY billing portal refuses a Sona Pro session too", r.status === 403, JSON.stringify(r));
  r = await call(R.session, "GET", "/api/checkout/session?id=cs_test_newbieselfbuy01");
  ok("…and the read-back names \"slp-self\" for a clinician's own", r.json.plan === "slp-self", JSON.stringify(r.json));
}

// ═════════════════════════ the family checkout: what each plan is really charged (1 Oct 2026) ═════════════════════════
// Until now nothing RAN app/api/checkout/route.ts: three suites read its text.
// With one plan that was survivable. With monthly back on sale (Travis: "a $10
// a month option ... that does not have a free trial. That's a pay today, but
// the $59.99 has a three-day trial") it is not: the route prices a sale from
// the charter count, so a monthly plan added to the table and nothing else
// would have been charged $59.99, or $99.99, EVERY MONTH, stamped as one of
// the fifty charter families, with every text pin still green. So this plays
// the route against the fake Stripe and reads what Stripe was asked for.
// The pricing switch is stubbed, not pinned: tests do not hold FREE_MODE.
//
// Nor WEB_SALES (1 Oct 2026, Travis: "i dont want them paying on the
// website"), the second switch in the same file: may a family pay on the
// website at all. The stub carries both, so the purchases below play the
// SELLING state whichever way the switch ships (the day the website sells
// again, these are the assertions that say it still charges the right
// amounts), and the blocks after them play the two refusals: Sona free, and
// the website not selling, where Stripe is never asked anything.
{
  const pricingFile = path.join(ROOT, "lib/pricing.ts"), checkoutFile = path.join(ROOT, "app/api/checkout/route.ts");
  const charterFile = path.join(ROOT, "app/api/charter/route.ts");
  const realPricing = cache.get(pricingFile);
  const stubPricing = (free, web) => cache.set(pricingFile, { exports: { FREE_MODE: free, WEB_SALES: web } });
  const loadCheckout = (free, web = true) => { stubPricing(free, web); cache.delete(checkoutFile); return L("app/api/checkout/route.ts"); };
  const loadCharter = (free, web) => { stubPricing(free, web); cache.delete(charterFile); return L("app/api/charter/route.ts"); };
  let CK = null;
  try { CK = loadCheckout(false); } catch (e) { console.log("(could not load the checkout route: " + (e && e.stack) + ")"); }
  ok("the family checkout route loads against the fake Stripe", !!(CK && CK.POST && CK.GET));
  if (CK) {
    delete process.env.STRIPE_PRICE_ID_ANNUAL5999; delete process.env.STRIPE_PRICE_ID_MONTHLY999;
    const created = () => S.calls.filter((c) => c[0] === "checkout.sessions.create").map((c) => c[1]);
    const searches = () => S.calls.filter((c) => c[0] === "subscriptions.search").length;
    const buy = async (body) => { const n = created().length; const r = await call(CK, "POST", "/api/checkout", { body }); return { r, p: created().length > n ? created()[created().length - 1] : null }; };
    const item = (p) => p.line_items[0];
    const charterSold = (n) => Array.from({ length: n }, (_, i) => ({ id: "sub_charter_" + i, status: "active", metadata: { tier: "charter" }, items: { data: [{ price: { recurring: { interval: "year" } } }] } }));
    const savedNoise = S.searchNoise;

    // ── while charter spots are open ──
    S.searchNoise = charterSold(3); CH._resetCharterMemo();
    let s0 = searches();
    let { r, p } = await buy({ plan: "monthly", email: "mom@example.com" });
    ok("monthly: Stripe is asked for $9.99, every month, as a subscription",
      r.status === 200 && r.json.ok && !!p && p.mode === "subscription" && p.line_items.length === 1 && item(p).quantity === 1 &&
      item(p).price_data.unit_amount === 999 && item(p).price_data.unit_amount === CH.MONTHLY_CENTS && item(p).price_data.currency === "usd" && item(p).price_data.recurring.interval === "month", JSON.stringify(p));
    ok("…charged at purchase: no trial of any kind on it",
      !!p && !(p.subscription_data && ("trial_period_days" in p.subscription_data || "trial_end" in p.subscription_data)) && !/trial/i.test(JSON.stringify(p)), JSON.stringify(p && p.subscription_data));
    ok("…never a charter spot, and never told it is one: no tier on the subscription, the session, the name or the way back",
      !!p && !/tier|charter/i.test(JSON.stringify(p)), JSON.stringify(p));
    ok("…and it does not even ask how many charter spots are left", searches() === s0, String(searches() - s0));
    ok("…Stripe's page says it is charged today, and never 'free'",
      !!p && /charged today/i.test(item(p).price_data.product_data.description) && !/free/i.test(item(p).price_data.product_data.name + item(p).price_data.product_data.description), JSON.stringify(p && item(p).price_data.product_data));
    ok("…and the way back says monthly", !!p && /[?&]plan=monthly(&|$)/.test(p.success_url) && /session_id=\{CHECKOUT_SESSION_ID\}/.test(p.success_url), p && p.success_url);
    ok("…with the buyer's email carried to Stripe", !!p && p.customer_email === "mom@example.com");

    ({ r, p } = await buy({ plan: "annual", email: "mom@example.com" }));
    ok("yearly, while spots are open: $59.99 a year, 3 free days, stamped as a charter sale",
      r.json.ok && !!p && item(p).price_data.unit_amount === 5999 && item(p).price_data.recurring.interval === "year" && p.subscription_data.trial_period_days === 3 &&
      p.subscription_data.metadata.tier === "charter" && p.metadata.tier === "charter" && /plan=annual&tier=charter/.test(p.success_url), JSON.stringify(p));

    // ── anything that is not exactly "monthly" is the yearly plan, with its free days ──
    for (const [label, body] of [["no plan at all", { email: "a@example.com" }], ['"month" (an August ad)', { plan: "month" }], ['"Monthly"', { plan: "Monthly" }], ['"monthly " with a space', { plan: "monthly " }], ["a list", { plan: ["monthly"] }], ["a typo", { plan: "montly" }]]) {
      ({ r, p } = await buy(body));
      ok("only the exact word buys monthly — " + label + " is the yearly plan with 3 free days",
        r.json.ok && !!p && item(p).price_data.recurring.interval === "year" && p.subscription_data.trial_period_days === 3, JSON.stringify(p && item(p).price_data));
    }

    // ── once the fifty charter spots are gone ──
    S.searchNoise = charterSold(50); CH._resetCharterMemo();
    ({ r, p } = await buy({ plan: "annual" }));
    ok("yearly, once the spots are gone: $99.99, stamped standard", !!p && item(p).price_data.unit_amount === 9999 && p.subscription_data.metadata.tier === "standard" && p.subscription_data.trial_period_days === 3, JSON.stringify(p && item(p).price_data));
    ({ r, p } = await buy({ plan: "monthly" }));
    ok("monthly does not move when the charter closes: still $9.99 a month, still no tier",
      !!p && item(p).price_data.unit_amount === 999 && item(p).price_data.recurring.interval === "month" && !/tier|charter|standard/i.test(JSON.stringify(p)), JSON.stringify(p));

    // ── a stale Stripe Price left in the environment ──
    S.searchNoise = charterSold(3); CH._resetCharterMemo();
    process.env.STRIPE_PRICE_ID_MONTHLY999 = "price_stale_from_august"; process.env.STRIPE_PRICE_ID_ANNUAL5999 = "price_annual_5999";
    ({ r, p } = await buy({ plan: "monthly" }));
    ok("monthly never charges a Price object from the environment (a stale one in Vercel would set its own amount)",
      !!p && !item(p).price && item(p).price_data.unit_amount === 999 && !/price_stale/.test(JSON.stringify(p)), JSON.stringify(p && p.line_items));
    ({ r, p } = await buy({ plan: "annual" }));
    ok("…while the yearly plan still uses its environment Price, and only while the charter is open", !!p && item(p).price === "price_annual_5999", JSON.stringify(p && p.line_items));
    delete process.env.STRIPE_PRICE_ID_MONTHLY999; delete process.env.STRIPE_PRICE_ID_ANNUAL5999;

    // ── a plain link can never charge today ──
    let n = created().length;
    r = await call(CK, "GET", "/api/checkout?plan=monthly");
    p = created().length > n ? created()[created().length - 1] : null;
    ok("a plain link with ?plan=monthly (an old ad, an email) opens the YEARLY plan with its free days — never a pay-today checkout",
      r.status === 303 && /^https:\/\/checkout\.stripe\.test\//.test(r.location || "") && !!p && item(p).price_data.recurring.interval === "year" && p.subscription_data.trial_period_days === 3, JSON.stringify({ status: r.status, loc: r.location, p: p && item(p).price_data }));

    // ── and while Sona is free, neither plan can be bought ──
    try {
      const FREE_CK = loadCheckout(true);
      n = created().length;
      r = await call(FREE_CK, "POST", "/api/checkout", { body: { plan: "monthly" } });
      const r2 = await call(FREE_CK, "POST", "/api/checkout", { body: { plan: "annual" } });
      ok("while Sona is free the checkout refuses both plans before any Stripe call", r.status === 410 && r2.status === 410 && created().length === n, r.status + " " + r2.status);
    } catch (e) { ok("the checkout route loads with the switch on free", false, String(e && e.stack)); }

    // ── and while the website does not sell, neither plan can be bought on it ──
    // The refusal has to be the SERVER's: hiding the plan screen's web card
    // leaves this endpoint reachable from a stale tab, an old ad link, or a
    // browser with the page's test seam forced on. "Before any Stripe call"
    // is counted on everything the fake Stripe was asked, not just sessions:
    // the yearly branch's first act is the charter count, and a refusal that
    // came after it would still pass a sessions-only check.
    try {
      const OFF_CK = loadCheckout(false, false);
      S.searchNoise = charterSold(3); CH._resetCharterMemo();   // no memo to answer the count quietly
      const asked = S.calls.length;
      const refused = (x) => x.status === 410 && !!x.json && x.json.ok === false && x.json.webSales === false && !x.json.url;
      r = await call(OFF_CK, "POST", "/api/checkout", { body: { plan: "monthly", email: "mom@example.com" } });
      const r2 = await call(OFF_CK, "POST", "/api/checkout", { body: { plan: "annual", email: "mom@example.com" } });
      const r3 = await call(OFF_CK, "POST", "/api/checkout");   // no body: what the plain-link path used to send
      ok("while the website does not sell, the checkout refuses the monthly plan: 410, ok:false", refused(r), JSON.stringify({ s: r.status, j: r.json }));
      ok("…and the yearly plan", refused(r2), JSON.stringify({ s: r2.status, j: r2.json }));
      ok("…and a request with no plan at all", refused(r3), JSON.stringify({ s: r3.status, j: r3.json }));
      ok("…saying where Premium IS bought, with no price in the sentence",
        r.json && r.json.error === "Sona Premium is bought in the Sona app on iPhone and iPad." && r2.json.error === r.json.error && !/\$|\d/.test(r.json.error), r.json && r.json.error);
      ok("…with no Stripe call of any kind: no session, no charter count, nothing", S.calls.length === asked, JSON.stringify(S.calls.slice(asked).map((c) => c[0])));
      // the refusal is the switch's, not a side effect of something missing
      delete process.env.STRIPE_SECRET_KEY;
      const r4 = await call(OFF_CK, "POST", "/api/checkout", { body: { plan: "annual" } });
      process.env.STRIPE_SECRET_KEY = "sk_test_caseload";
      ok("…and it is refused before the Stripe key is even read (410, not the missing-key 500)", refused(r4), JSON.stringify({ s: r4.status, j: r4.json }));

      const home = (x) => { try { const u = new URL(x.location); return x.status === 303 && u.origin === "https://sona.test.invalid" && u.pathname === "/" && u.search === ""; } catch { return false; } };
      const g = await call(OFF_CK, "GET", "/api/checkout");
      const g2 = await call(OFF_CK, "GET", "/api/checkout?plan=monthly");
      ok("a plain link (an old ad, an email) lands on the home page: 303 to \"/\", never to Stripe", home(g) && home(g2), JSON.stringify([g.status, g.location, g2.status, g2.location]));
      ok("…as itself, not as a failed checkout", !/checkout=failed/.test((g.location || "") + (g2.location || "")), g.location);
      ok("…and the link asked Stripe nothing either", S.calls.length === asked, JSON.stringify(S.calls.slice(asked).map((c) => c[0])));

      // both switches set: "Sona is free" is the truer sentence, and it wins
      const BOTH = loadCheckout(true, false);
      r = await call(BOTH, "POST", "/api/checkout", { body: { plan: "annual" } });
      ok("while Sona is free the free refusal still speaks first, whatever the website switch says", r.status === 410 && /Sona is free/.test(r.json.error || "") && S.calls.length === asked, JSON.stringify(r.json));
    } catch (e) { ok("the checkout route loads with the website not selling", false, String(e && e.stack)); }

    // ── /api/charter, the price every static page asks for, in the same three states ──
    // With the website not selling there is no web price, so the answer
    // carries none: a reader that printed one would be quoting a checkout that
    // refuses. And Stripe is not asked for a count nobody can change.
    try {
      const priced = (j) => ["price", "standard", "label", "monthly"].filter((k) => k in j);
      const OFF_CR = loadCharter(false, false);
      S.searchNoise = charterSold(3); CH._resetCharterMemo();
      let asked = S.calls.length;
      r = await call(OFF_CR, "GET", "/api/charter");
      ok("/api/charter, while the website does not sell: exactly { ok, free:false, webSales:false, cap, taken:0, left:0, open:false, source:\"off\" }",
        r.status === 200 && JSON.stringify(r.json) === JSON.stringify({ ok: true, free: false, webSales: false, cap: CH.CHARTER_CAP, taken: 0, left: 0, open: false, source: "off" }), JSON.stringify(r.json));
      ok("…no price field and no dollar figure anywhere in it", !!r.json && priced(r.json).length === 0 && !/\$/.test(JSON.stringify(r.json)), JSON.stringify(r.json));
      ok("…and Stripe was not asked for the count", S.calls.length === asked, JSON.stringify(S.calls.slice(asked).map((c) => c[0])));
      const raw = await OFF_CR.GET(new NextRequest("https://sona.test.invalid/api/charter", { headers: { "x-real-ip": "10.77.0.9" } }));
      ok("…cacheable at the edge like the priced answer (speaksona.com asks on every visit)", /s-maxage=60/.test(raw.headers.get("cache-control") || ""), raw.headers.get("cache-control"));

      const ON_CR = loadCharter(false, true);
      CH._resetCharterMemo(); const s1 = searches();
      r = await call(ON_CR, "GET", "/api/charter");
      ok("/api/charter, while the website sells: the live count and every price, and it says so",
        r.status === 200 && r.json.ok === true && r.json.free === false && r.json.webSales === true && r.json.source === "stripe" && r.json.taken === 3 && r.json.left === CH.CHARTER_CAP - 3 && r.json.open === true &&
        r.json.price === CH.CHARTER_PRICE && r.json.standard === CH.STANDARD_PRICE && r.json.label === CH.CHARTER_LABEL && r.json.monthly === CH.MONTHLY_PRICE && searches() === s1 + 1, JSON.stringify(r.json));

      asked = S.calls.length; CH._resetCharterMemo();
      const answers = [];
      for (const [free, web] of [[true, true], [true, false]]) answers.push((await call(loadCharter(free, web), "GET", "/api/charter")).json);
      ok("/api/charter, while Sona is free: free:true, no price, no Stripe call, whatever the website switch says",
        answers.every((j) => j && j.ok === true && j.free === true && j.open === false && priced(j).length === 0) && S.calls.length === asked, JSON.stringify(answers));
      ok("`free` and `webSales` are booleans in every answer (parents.html reads only `free`; slp.html reads an explicit webSales:false)",
        [...answers, (await call(OFF_CR, "GET", "/api/charter")).json, (await call(ON_CR, "GET", "/api/charter")).json].every((j) => typeof j.free === "boolean" && typeof j.webSales === "boolean"));
    } catch (e) { ok("the charter route loads against the stubbed switches", false, String(e && e.stack)); }

    S.searchNoise = savedNoise; CH._resetCharterMemo();
  }
  if (realPricing) cache.set(pricingFile, realPricing); else cache.delete(pricingFile);
  cache.delete(checkoutFile); cache.delete(charterFile);

  // ── a rail off sale is not a cancelled subscription ──
  // Everyone who already pays through Stripe keeps their plan, so the routes
  // that serve THEM must not open or shut with the website switch: restore by
  // email, the receipt for a Stripe form opened before the flip and paid
  // after it, the family billing page, and the success page that reads the
  // receipt. Legacy clinician receipts, retired endpoints and charter counts
  // also stay independent. Those routes are run for real further up
  // and down this file with the REAL lib/pricing.ts; this is the pin that
  // says why they pass: none of them reads the switch at all.
  for (const f of ["app/api/subscription/route.ts", "app/api/checkout/session/route.ts", "app/api/portal/route.ts", "app/subscribe/success/page.tsx",
    "app/api/slp/plan/route.ts", "app/api/slp/plan/portal/route.ts", "lib/charter.ts", "lib/caseload.ts"]) {
    const code = noComments(read(f));
    ok(f + " does not read the website-sales switch", !!code && !/WEB_SALES|webSales/.test(code) && !/from "@\/lib\/pricing"/.test(code));
  }
}

// ═════════════════════════ the receipt: finished, and for which plan (1 Oct 2026) ═════════════════════════
{
  // A checkout session exists from the moment Stripe's form opens, and its id
  // is in that form's address. The read-back answered ok for any id it knew,
  // and the success page switches Premium on at ok.
  S.sessions.set("cs_test_familyopen00001", { id: "cs_test_familyopen00001", status: "open", metadata: {}, subscription: null });
  let r = await call(R.session, "GET", "/api/checkout/session?id=cs_test_familyopen00001");
  ok("a checkout that was opened and never finished is not a receipt", r.status === 402 && r.json.ok === false, JSON.stringify(r.json));
  S.sessions.set("cs_test_familyexpired01", { id: "cs_test_familyexpired01", status: "expired", metadata: {}, subscription: null });
  r = await call(R.session, "GET", "/api/checkout/session?id=cs_test_familyexpired01");
  ok("…nor is one that expired", r.status === 402 && r.json.ok === false, JSON.stringify(r.json));
  S.subs.set("sub_family_monthly", { id: "sub_family_monthly", status: "active", customer: "cus_fam_mo", metadata: {}, trial_end: null,
    items: { data: [{ current_period_end: nowS() + 30 * 86400, price: { unit_amount: 999, recurring: { interval: "month" } } }] } });
  S.sessions.set("cs_test_familymonthly01", { id: "cs_test_familymonthly01", status: "complete", metadata: {}, customer_details: { email: "mom@example.com" }, subscription: "sub_family_monthly" });
  r = await call(R.session, "GET", "/api/checkout/session?id=cs_test_familymonthly01");
  ok("a finished monthly purchase reads back as monthly: $9.99, a month interval, no trial end",
    r.status === 200 && r.json.ok && r.json.interval === "month" && r.json.amountCents === 999 && r.json.trialEnd === null && r.json.plan === null, JSON.stringify(r.json));
  const succ = noComments(read("app/subscribe/success/page.tsx"));
  ok("the success page takes the plan from Stripe's interval, not from the address",
    // working the plan out is not enough: the sentence is drawn from the
    // `plan` state, so the answer has to be put there too
    /j\.interval === "month" \? "monthly" : j\.interval === "year" \? "annual" : planUrl;\s*setPlan\(planQ\)/.test(succ) && succ.indexOf('j.interval === "month"') < succ.indexOf("setPaid(true)"), "a ?plan= in the URL once chose the sentence about what was charged");
  ok("…and never tells a monthly buyer they hold the charter price", /charter && plan === "annual"/.test(succ));

  S.customers.push({ id: "cus_fam_mo", email: "monthly.mom@example.com" });
  r = await call(R.subscription, "GET", "/api/subscription?email=monthly.mom@example.com");
  ok("a monthly family subscription restores by email, like a yearly one", r.status === 200 && r.json.active === true, JSON.stringify(r.json));
  CH._resetCharterMemo();
  const spots = await CH.charterSpots({ subscriptions: { search: async () => ({ data: [{ ...S.subs.get("sub_family_monthly"), metadata: { tier: "charter" } }], has_more: false }) } });
  ok("…and is never one of the fifty charter spots, whatever it is stamped with", spots.taken === 0 && spots.source === "stripe", JSON.stringify(spots));
  CH._resetCharterMemo();
}

// Existing clinic owners keep their practice view. A member joins only
// after affirmative consent, and the owner sees counts without child data.
{
  const kv = async (cmd) => kvExec(cmd);
  const storedOf = (k) => { try { return JSON.parse(KV.K.get(k)); } catch { return null; } };
  const day = (n) => new Date(Date.now() + n * 86400000).toISOString().slice(0, 10);
  const T = day(0);
  const OWN = "olivia.owner@brightsteps.example", ZOE = "zoe@brightsteps.example", BETH = "beth@brightsteps.example";
  const NEWM = "new.member@brightsteps.example", PEND = "pending@brightsteps.example";
  seedAcct(OWN, { terms: C.PRO_TERMS, code: "olivia-k4", familyKey: "OLIVKEY2", name: "Olivia Owner" });
  KV.K.set("slpacct:" + OWN, JSON.stringify({ ...JSON.parse(KV.K.get("slpacct:" + OWN)), clinic: "Bright Steps Therapy" }));
  seedAcct(ZOE, { terms: C.PRO_TERMS, code: "zoe-k4", familyKey: "ZOEKEY23", name: "Zoe Adams" });
  seedAcct(BETH, { terms: C.PRO_TERMS, code: "beth-k4", familyKey: "BETHKEY2", name: "Beth Carter" });

  let r;
  // ── the trial starts, and the redirect activates it ──
  const tEnd = nowS() + 14 * 86400;
  mkSub("sub_olivia_clinic", { slp: OWN, plan: "slp-clinic", customer: "cus_olivia", status: "trialing", interval: "month", periodEnd: tEnd });
  S.subs.get("sub_olivia_clinic").trial_end = tEnd;
  S.sessions.set("cs_test_oliviaclinic001", { id: "cs_test_oliviaclinic001", status: "complete", metadata: { plan: "slp-clinic", slp: OWN }, subscription: "sub_olivia_clinic" });
  S.sessions.set("cs_test_oliviaclinicXzoe", { id: "cs_test_oliviaclinicXzoe", status: "complete", metadata: { plan: "slp-clinic", slp: OWN }, subscription: "sub_olivia_clinic" });
  r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_oliviaclinicXzoe", { as: ZOE });
  ok("the owner's checkout session activates nothing for anyone else", r.json.activated === false && !(storedOf("slpplan-clinic:" + ZOE) || {}).sub && r.json.clinic.role === null, JSON.stringify(r.json));
  r = await call(R.plan, "GET", "/api/slp/plan?session=cs_test_oliviaclinic001", { as: OWN });
  const c0 = r.json.clinic || {};
  ok("the owner's own redirect activates Sona Clinic: activatedPlan \"clinic\", mirrored under slpplan-clinic:<owner>, trialing with its end date",
    r.json.activated === true && r.json.activatedPlan === "clinic" && JSON.parse(KV.K.get("slpplan-clinic:" + OWN)).sub === "sub_olivia_clinic" &&
    c0.role === "owner" && c0.active === true && storedOf("slpplan-clinic:" + OWN).trialEnd === tEnd, JSON.stringify(c0));
  ok("old clinic owners get free access with no prices, trials or offers",
    r.json.dashboard.open && r.json.active && r.json.source === "free" && r.json.self.active && !r.json.pro.offer && !c0.offer &&
    !/price|trial|checkout|\$/i.test(JSON.stringify(r.json)));

  // ── the team ──
  r = await call(R.team, "GET", "/api/slp/team", {});
  ok("the team needs a signed-in clinician (401)", r.status === 401);
  r = await call(R.team, "GET", "/api/slp/team", { as: OWN });
  ok("the owner's view, before anyone is added: role owner, 25 seats, 1 used (the owner), one row — theirs",
    r.status === 200 && r.json.role === "owner" && r.json.active === true && r.json.seats === 25 && r.json.used === 1 &&
    r.json.rows.length === 1 && r.json.rows[0].you === true && r.json.rows[0].email === OWN && r.json.rows[0].name === "Olivia Owner", JSON.stringify(r.json));
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "add", email: "not-an-email" } });
  const r2 = await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "add", email: OWN } });
  ok("adding needs a real address, and not the owner's own", r.status === 400 && r2.status === 400, JSON.stringify([r.json, r2.json]));
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "add", email: ZOE }, headers: { origin: "https://evil.example" } });
  ok("…and comes from Sona's own page only", r.status === 403, JSON.stringify(r.json));
  RESEND.sent.length = 0;
  const links = {};
  for (const who of [ZOE, BETH, NEWM, PEND]) {
    r = await call(R.team, "POST", "https://speaksona.com/api/slp/team", { as: OWN, body: { action: "add", email: who.toUpperCase() } });
    const m = RESEND.sent.at(-1) || {};
    links[who] = (m.text || "").match(/https:\/\/app\.speaksona\.com\/api\/slp\/team\/accept\?token=[\w%-]+/)?.[0];
    if (!(r.status === 200 && r.json.sent === true && r.json.resent === false && [].concat(m.to)[0] === who)) ok("adding " + who, false, JSON.stringify([r.json, m.to]));
  }
  ok("the owner adds four clinicians: each is emailed a link of their own to /api/slp/team/accept", Object.values(links).every(Boolean) && RESEND.sent.length === 4, JSON.stringify(links));
  const inv = RESEND.sent[0] || {};
  const invWords = (inv.html || "") + (inv.text || "");
  ok("…the email names who added them and the practice, and says exactly what the owner will see: two counts, never a child",
    inv.subject === "Olivia Owner at Bright Steps Therapy added you to Sona Clinic" && /Olivia Owner at Bright Steps Therapy added you to their Sona team. Free for you and every family you work with/.test(inv.text || "") &&
    /How many children you have on Sona, and how many of them practiced in the last 7 days\. Never a child's name, initials, sounds or pass rate\./.test(inv.text || "") &&
    /works once and expires in 14 days/.test(inv.text || "") && !/\$|trial|unlimited|accuracy|score/i.test(invWords), JSON.stringify(inv.text));
  // 18 Nov 2026 (review): the link no longer signs anyone in, and the email
  // no longer says it does.
  ok("…and never says the link signs them in: after joining, they sign in with this address",
    !/signs you in/i.test(invWords) && /after you join, sign in with this email address/.test(inv.text || ""), JSON.stringify(inv.text));
  const invKey = [...KV.K.keys()].find((k) => k.startsWith("slpteaminv:"));
  ok("…its token is kept only as a hash, for fourteen days, naming owner and member",
    !!invKey && /^slpteaminv:[0-9a-f]{64}$/.test(invKey) && KV.TTL.get(invKey) === 14 * 86400 && !Object.values(links).some((l) => invKey.includes(decodeURIComponent(l.split("token=")[1]))) &&
    Object.keys(JSON.parse(KV.K.get(invKey))).sort().join() === "member,owner", invKey);
  ok("…and each invited seat names the one link that may join it, by that hash (a Resend retires the last)",
    [ZOE, BETH, NEWM, PEND].every((who) => { const row = JSON.parse(KV.H.get("slpteam:" + OWN).get(who)); return /^[0-9a-f]{64}$/.test(row.inv || "") && KV.K.has("slpteaminv:" + row.inv); }));
  ok("…and the membership lives in slpteam:<owner>, never on an account",
    KV.H.get("slpteam:" + OWN)?.size === 4 && JSON.parse(KV.H.get("slpteam:" + OWN).get(ZOE)).state === "invited" && !KV.K.has("slpteam-of:" + ZOE) &&
    !("team" in JSON.parse(KV.K.get("slpacct:" + OWN))) && !("team" in JSON.parse(KV.K.get("slpacct:" + ZOE))));

  // invited is not joined: it covers nobody and shows nothing
  ok("a pending invitation grants no clinic privileges, while the dashboard and families are free",
    (await C.dashboardOpen(ZOE, { kv, stripe: client })) && (await C.covered(ZOE, { kv, stripe: client })) &&
    (await C.clinicStatus(ZOE, { kv, stripe: client })).role === null);
  r = await call(R.play, "POST", "/api/slp/play", { as: ZOE, body: { key: "hoops", sound: "R", pos: "i", age: "5-6" } });
  ok("play now works without joining a team", r.status === 200 && r.json.go, JSON.stringify(r.json));
  r = await call(R.team, "GET", "/api/slp/team", { as: OWN });
  ok("…and the owner sees an invited row with no name and no numbers",
    r.json.used === 5 && r.json.rows.filter((x) => x.state === "invited").length === 4 &&
    r.json.rows.filter((x) => x.state === "invited").every((x) => x.name === "" && x.children === null && x.practicedWeek === null && x.linkReady === false), JSON.stringify(r.json.rows));

  // ── Zoe's caseload, which the owner's two numbers must count as her own Today page does ──
  const zr = A.rosterKey("zoe-k4");
  const out = (d, a) => ({ S: { attempts: a, passes: 1, days: { [d]: { a, p: 1 } } } });
  hash(zr).set("kidZ1", JSON.stringify({ childId: "kidZ1", child: "Zephyrine", age: "6", at: iso(), outcomes: out(day(-1), 4) }));     // practiced
  hash(zr).set("kidZ2", JSON.stringify({ childId: "kidZ2", child: "Quillon", age: "7", at: iso(), outcomes: out(day(-10), 3) }));      // not this week
  hash(zr).set("kidZ3", JSON.stringify({ childId: "kidZ3", child: "Archie", age: "5", at: iso(), outcomes: out(day(0), 9) }));         // archived
  hash(zr).set("kidZ4", JSON.stringify({ childId: "kidZ4", child: "Gonzalo", age: "8", at: iso(), outcomes: out(day(0), 9) }));        // removed
  hash(zr).set("kidZ6", JSON.stringify({ childId: "kidZ6", child: "Homer", age: "6", at: iso(), outcomes: {} }));                     // homework reps only
  hash(zr).set("kidZ7", JSON.stringify({ childId: "kidZ7", child: "Oldham", age: "6", at: iso(), outcomes: {} }));                    // reps for an old assignment
  hash(zr).set("kidZ9", JSON.stringify({ childId: "kidZ9", child: "Edgar", age: "9", at: iso(), outcomes: out(day(-7), 2) }));         // the 8th day back
  hash("slpmeta:zoe-k4").set("kidZ3", JSON.stringify({ archived: true, updatedAt: iso() }));
  hash("slpmeta:zoe-k4").set("kidZ5", JSON.stringify({ joinedAt: iso(), updatedAt: iso() }));                                         // claimed, not synced yet
  hash("slpgone:zoe-k4").set("kidZ4", iso());
  const hwOf = (id) => ({ id, title: "Words", note: "", sounds: ["S"], pos: "i", repsPerDay: 5, words: null, start: day(-5), due: day(5), by: "Zoe", createdAt: iso(), aboveNorm: [], modelClip: null });
  hash("hw:zoe-k4").set("kidZ6", JSON.stringify({ hw: hwOf("hwA"), progress: { id: "hwA", days: { [day(-2)]: 5 }, updatedAt: iso() } }));
  hash("hw:zoe-k4").set("kidZ7", JSON.stringify({ hw: hwOf("hwB"), progress: { id: "hwOLD", days: { [day(0)]: 5 }, updatedAt: iso() } }));
  hash("slp:ZOE-K4").set("kidZ8", JSON.stringify({ childId: "kidZ8", child: "Legacia", age: "6", at: iso(), outcomes: out(day(-3), 2) })); // the case-mismatch bug's leftover

  // ── accepting ──
  // 18 Nov 2026 (review): opening the link (a GET, which a district's link
  // scanner does to every link in an email) changes nothing; only the Join
  // button on its page (a POST) joins, and joining never signs anyone in.
  let before0 = KV.log.length;
  r = await call(R.teamAccept, "GET", links[ZOE]);
  const gWrites = KV.log.slice(before0).filter((c) => /^(SET|HSET|HSETNX|DEL|HDEL|GETDEL|EXPIRE|INCR)$/.test(c[0]) && !/^slpplan(-clinic)?:/.test(c[1]));
  ok("OPENING Zoe's link joins nobody and signs nobody in: a page with one Join button, who asked, and what they will see",
    r.status === 200 && !r.cookie && /<form method="post" action="\/api\/slp\/team\/accept\?token=/.test(r.text) && /Join your clinic/.test(r.text) &&
    /Olivia Owner at Bright Steps Therapy added you to their Sona team/.test(r.text) && /Never a child&#39;s name, initials, sounds or pass rate\./.test(r.text) &&
    /noindex/.test(r.headers.get("x-robots-tag") || "") && r.headers.get("referrer-policy") === "same-origin" && r.headers.get("cache-control") === "no-store" &&
    gWrites.length === 0 && JSON.parse(KV.H.get("slpteam:" + OWN).get(ZOE)).state === "invited" && !KV.K.has("slpteam-of:" + ZOE), JSON.stringify([r.status, gWrites]));
  r = await call(R.teamAccept, "GET", links[ZOE]);
  ok("…opened twice (a scanner, then Zoe), it still works", r.status === 200 && /Join your clinic/.test(r.text));
  r = await call(R.teamAccept, "POST", links[ZOE], { headers: { origin: "https://evil.example" } });
  ok("…its Join button answers Sona's own page only", r.status === 200 && !/Join your clinic/.test(r.text) && JSON.parse(KV.H.get("slpteam:" + OWN).get(ZOE)).state === "invited");
  const leadsAtJoin = OUT.filter((o) => o.url.endsWith("/api/lead")).length;
  r = await call(R.teamAccept, "POST", links[ZOE]);
  ok("Zoe presses Join in a browser not signed in: no cookie, and the sign-in page says she joined (joined=team)",
    r.status === 303 && r.location === "https://app.speaksona.com/slp-login.html?joined=team" && !r.cookie, JSON.stringify([r.status, r.location, r.cookie]));
  ok("…both keys now agree: her row is active (no link left on it), and slpteam-of:<zoe> names the owner",
    JSON.parse(KV.H.get("slpteam:" + OWN).get(ZOE)).state === "active" && !!JSON.parse(KV.H.get("slpteam:" + OWN).get(ZOE)).acceptedAt &&
    !("inv" in JSON.parse(KV.H.get("slpteam:" + OWN).get(ZOE))) && KV.K.get("slpteam-of:" + ZOE) === OWN);
  ok("…and her account is untouched: still Sona Pro's terms, no plan written on it",
    JSON.parse(KV.K.get("slpacct:" + ZOE)).terms === C.PRO_TERMS && JSON.parse(KV.K.get("slpacct:" + ZOE)).code === "zoe-k4" && !("freeDashboard" in JSON.parse(KV.K.get("slpacct:" + ZOE))));
  r = await call(R.teamAccept, "GET", links[ZOE]);
  const r4 = await call(R.teamAccept, "POST", links[ZOE]);
  ok("the link works once", /\/slp-login\.html\?err=expired$/.test(r.location || "") && !r.cookie && r4.status === 303 && /err=expired$/.test(r4.location || ""), JSON.stringify([r.location, r4.location]));
  r = await call(R.teamAccept, "GET", "/api/slp/team/accept?token=madeup");
  ok("…and a made-up one opens nothing", /err=expired$/.test(r.location || "") && !r.cookie);
  ok("the sign-in page says, in words with no plan name or price, that they joined and should sign in",
    /qp\.get\("joined"\)==="team"/.test(read("public/slp-login.html")) && /You’ve joined your clinic’s Sona team\. Sign in with the email your invite went to\./.test(read("public/slp-login.html")));

  const zs = await call(R.plan, "GET", "/api/slp/plan", { as: ZOE });
  const zc = zs.json.clinic || {};
  ok("a joined clinician gets the same free access", zs.json.dashboard.open && zs.json.active && zs.json.source === "free" && zs.json.self.active);
  ok("…her clinic block says whose: role member, Olivia Owner, Bright Steps Therapy — nothing on offer",
    zc.role === "member" && zc.active === true && zc.ownerName === "Olivia Owner" && zc.practiceName === "Bright Steps Therapy" && zc.offer === false &&
    zs.json.pro.offer === false && !JSON.stringify(zc).includes(OWN), JSON.stringify(zc));
  const zfam = await call(R.covered, "POST", "/api/slp/covered", { body: { code: "zoe-k4", ticket: A.signTicket("zoe-k4", 400, "kidZnew") } });
  KV.K.set("slpredeem-owner:" + ZOE, "60");
  const zred = await call(R.redeem, "POST", "/api/slp/redeem", { body: { code: "zoe-k4", key: "ZOEKEY23", childId: "kidZnew" } });
  ok("…so her families are covered, and her link has no cap (more than 60 families)",
    zfam.json.covered === true && zred.status === 200 && zred.json.valid === true, JSON.stringify([zfam.json, zred.json]));
  const zroster = await call(R.roster, "GET", "/api/slp", { as: ZOE });
  ok("…and her caseload reads", zroster.status === 200 && zroster.json.ok === true);
  // Team members can play session games just like any other clinician.
  const zplay = await call(R.play, "POST", "/api/slp/play", { as: ZOE, body: { key: "hoops", sound: "R", pos: "i", age: "5-6" } });
  ok("…and Play now answers her as it answers a Sona Pro clinician", zplay.status === 200 && zplay.json.ok === true && typeof zplay.json.go === "string", JSON.stringify(zplay.json));
  hash(A.rosterKey("zoe-k4")).delete("kidZnew");
  // (her own GET /api/slp just healed the legacy key, as it does; put the leftover back for the owner's read)
  hash("slp:ZOE-K4").set("kidZ8", JSON.stringify({ childId: "kidZ8", child: "Legacia", age: "6", at: iso(), outcomes: out(day(-3), 2) }));
  hash(zr).delete("kidZ8");
  r = await call(R.team, "GET", "/api/slp/team", { as: ZOE });
  ok("her own team answer: role member, who added her and the practice",
    r.json.role === "member" && r.json.owner === OWN && r.json.ownerName === "Olivia Owner" && r.json.practiceName === "Bright Steps Therapy" && !("rows" in r.json), JSON.stringify(r.json));
  r = await call(R.team, "POST", "/api/slp/team", { as: ZOE, body: { action: "add", email: "friend@brightsteps.example" } });
  ok("…a member cannot add anyone (403)", r.status === 403 && !r.json.needPlan, JSON.stringify(r.json));
  r = await call(R.plan, "POST", "/api/slp/plan", { as: ZOE, body: { plan: "clinic" } });
  ok("clinic members cannot start checkout", r.status === 410 && !r.json.url);
  S.calls.length = 0;
  r = await call(R.portal, "POST", "/api/slp/plan/portal", { as: ZOE });
  ok("members cannot open the owner's billing portal", r.status === 410 && !r.json.url && !S.calls.length);

  r = await call(R.teamAccept, "POST", links[NEWM]);
  ok("a clinician with no account yet: Join makes no account, no cookie and no lead (the sign-in page, with its consent line, does that)",
    r.status === 303 && /joined=team$/.test(r.location || "") && !r.cookie && !KV.K.has("slpacct:" + NEWM) &&
    OUT.filter((o) => o.url.endsWith("/api/lead")).length === leadsAtJoin, JSON.stringify([r.location, KV.K.get("slpacct:" + NEWM)]));
  KV.K.set("slptok:" + A.hashToken("newm-signin"), NEWM);
  r = await call(R.verify, "POST", "/api/slp/auth/verify?token=newm-signin");
  const nu = JSON.parse(KV.K.get("slpacct:" + NEWM) || "{}");
  ok("sign-in after joining a clinic also uses free terms",
    (r.cookie || "").includes("slp_session=") && nu.terms === C.FREE_THERAPIST_TERMS && !("freeDashboard" in nu) &&
    (await C.dashboardOpen(NEWM, { kv, stripe: client })) === true, JSON.stringify(nu));
  r = await call(R.teamAccept, "POST", links[BETH], { as: BETH });
  ok("a clinician already signed in here goes straight to their dashboard settings (joined=team), with no new cookie",
    r.status === 303 && r.location === "https://app.speaksona.com/slp.html?joined=team#premium" && !r.cookie, JSON.stringify([r.location, r.cookie]));

  // ── the owner's view ──
  const before = KV.log.length;
  const legacyBefore = JSON.stringify([...KV.H.get("slp:ZOE-K4")]);
  r = await call(R.team, "GET", "/api/slp/team?today=" + T, { as: OWN });
  const rows = r.json.rows || [];
  ok("the owner sees 5 of 25 seats: their own row first, then by NAME — never by a count",
    r.json.used === 5 && rows.map((x) => x.email).join() === [OWN, BETH, NEWM, PEND, ZOE].join(), JSON.stringify(rows.map((x) => x.email)));
  const zrow = rows.find((x) => x.email === ZOE) || {};
  ok("Zoe's two numbers count what her own Today page counts: 7 children (archived, removed left out; claimed-not-synced and the legacy key in), 3 practiced in the last 7 days",
    zrow.state === "active" && zrow.name === "Zoe Adams" && zrow.children === 7 && zrow.practicedWeek === 3 && zrow.linkReady === true, JSON.stringify(zrow));
  const nrow = rows.find((x) => x.email === NEWM) || {}, brow = rows.find((x) => x.email === BETH) || {}, prow = rows.find((x) => x.email === PEND) || {};
  ok("…a joined clinician with no caseload yet reads 0 and 0 (link not ready), one with an empty caseload 0 and 0, an invited one nothing",
    nrow.children === 0 && nrow.practicedWeek === 0 && nrow.linkReady === false && brow.children === 0 && brow.linkReady === true &&
    prow.state === "invited" && prow.children === null && prow.name === "", JSON.stringify([nrow, brow, prow]));
  ok("…every row is exactly { email, name, state, children, practicedWeek, linkReady, you? }",
    rows.every((x) => Object.keys(x).filter((k) => k !== "you").sort().join() === "children,email,linkReady,name,practicedWeek,state"), JSON.stringify(rows));
  const body = JSON.stringify(r.json);
  ok("NOTHING about any child is in the answer: no name, no id, no age, no sound, no outcome, no homework, no rate",
    !/Zephyrine|Quillon|Archie|Gonzalo|Homer|Oldham|Edgar|Legacia|kidZ|outcomes|sounds|"age"|"S"|hwA|pass|rate|average|rank/i.test(body), body);
  const writes = KV.log.slice(before).filter((c) => /^(SET|HSET|HSETNX|DEL|HDEL|GETDEL|EXPIRE|INCR)$/.test(c[0]) && !/^slpplan(-clinic)?:/.test(c[1]));
  ok("…and reading it WROTE nothing: not the legacy roster key (only her own dashboard heals that), not a mirror's neighbour, nothing",
    writes.length === 0 && JSON.stringify([...KV.H.get("slp:ZOE-K4")]) === legacyBefore, JSON.stringify(writes));
  r = await call(R.team, "GET", "/api/slp/team?today=" + day(-1), { as: OWN });
  ok("the 7 days end on the VIEWER's date when the page sends it (a day behind the server: the 8th day back counts, today's does not)",
    (r.json.rows.find((x) => x.email === ZOE) || {}).practicedWeek === 4, JSON.stringify(r.json.rows.find((x) => x.email === ZOE)));
  r = await call(R.team, "GET", "/api/slp/team?today=2020-01-01", { as: OWN });
  const r3 = await call(R.team, "GET", "/api/slp/team?today=" + T.slice(0, 8) + "99", { as: OWN });
  ok("…but a date more than a day from the server's, or not a date, is ignored", (r.json.rows.find((x) => x.email === ZOE) || {}).practicedWeek === 3 &&
    (r3.json.rows.find((x) => x.email === ZOE) || {}).practicedWeek === 3);

  // the founder's list says who is on which plan, and whose dashboard is free
  const fl = Object.fromEntries((await F.readClinicians()).map((c) => [c.email, c]));
  ok("the founder sees the owner as \"clinic trial\" and a joined clinician as \"clinic member\" (an invited one as nothing)",
    fl[OWN].caseload === "clinic trial" && fl[OWN].own === "clinic trial" && fl[ZOE].caseload === "clinic member" && fl[ZOE].own === "clinic member" &&
    !(PEND in fl), JSON.stringify([fl[OWN], fl[ZOE]].map((c) => [c.caseload, c.own])));
  ok("the founder sees free dashboard access for every billing status", Object.values(fl).every(c => c.dashboard === "free"));
  ok("…in a Dashboard column on /leads.html", /\["dashboard", "Dashboard"\]/.test(noComments(read("public/leads.html"))));

  // ── one team at a time ──
  // 18 Nov 2026 (review): adding no longer tells an owner whether an address
  // is on another practice's plan (it answered 409 "They're on another
  // clinic's Sona plan" to any owner who asked). The invite goes; the page
  // behind it tells the clinician, and only them.
  const OWN2 = "second.owner@otherplace.example";
  seedAcct(OWN2, { terms: C.PRO_TERMS, code: "second-k4", familyKey: "SECKEY23", name: "Sam Second" });
  mkSub("sub_second_clinic", { slp: OWN2, plan: "slp-clinic", customer: "cus_second", status: "active", interval: "month" });
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN2, body: { action: "add", email: ZOE } });
  const zoe2 = ((RESEND.sent.at(-1) || {}).text || "").match(/https:\/\/sona\.test\.invalid(\/api\/slp\/team\/accept\?token=[\w%-]+)/)?.[1];
  ok("another clinic adding someone already on one is answered like any add: nothing says another practice has them",
    r.status === 200 && r.json.sent === true && !/another|clinic's Sona plan/.test(JSON.stringify(r.json)) && !!zoe2, JSON.stringify(r.json));
  r = await call(R.teamAccept, "GET", zoe2);
  ok("…the page behind Zoe's link tells HER that joining takes her off the clinic she is on",
    r.status === 200 && /Joining this one takes you off it\./.test(r.text) && /Join your clinic/.test(r.text) && KV.K.get("slpteam-of:" + ZOE) === OWN);
  await call(R.team, "POST", "/api/slp/team", { as: OWN2, body: { action: "remove", email: ZOE } });
  r = await call(R.teamAccept, "GET", zoe2);
  ok("…and a seat the owner removed takes its link with it", /err=expired$/.test(r.location || "") && KV.K.get("slpteam-of:" + ZOE) === OWN, JSON.stringify(r.location));
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "add", email: OWN2 } });
  const own2Link = ((RESEND.sent.at(-1) || {}).text || "").match(/https:\/\/sona\.test\.invalid(\/api\/slp\/team\/accept\?token=[\w%-]+)/)?.[1];
  const g2 = await call(R.teamAccept, "GET", own2Link);
  r = await call(R.teamAccept, "POST", own2Link);
  ok("a clinician who OWNS a live Sona Clinic plan cannot join another (its owner view would hide the membership, and its Leave button): the page says why, and nothing is written",
    g2.status === 200 && /You have your own clinic team/.test(g2.text) && !/<form/.test(g2.text) && r.status === 200 && /You have your own clinic team/.test(r.text) &&
    !KV.K.has("slpteam-of:" + OWN2) && JSON.parse(KV.H.get("slpteam:" + OWN).get(OWN2)).state === "invited", JSON.stringify([g2.status, r.status]));
  await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "remove", email: OWN2 } });

  // ── seats ──
  for (let i = 0; i < 20; i++) hash("slpteam:" + OWN).set("filler" + i + "@brightsteps.example", JSON.stringify({ state: "invited", addedAt: iso() }));
  const sentToday = () => Number(KV.K.get("slpteammail:" + OWN + ":" + T) || 0);
  const spentBefore = sentToday();
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "add", email: "one.more@brightsteps.example" } });
  ok("seat 26 is refused: all 25 in use (the owner and invited seats count), email us to add more",
    r.status === 409 && r.json.error === "All 25 seats on your clinic's plan are in use. Email hello@speaksona.com to add more." && !KV.H.get("slpteam:" + OWN).has("one.more@brightsteps.example"), JSON.stringify(r.json));
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "add", email: PEND } });
  ok("…while sending an invited clinician's link again takes no new seat", r.status === 200 && r.json.resent === true && r.json.sent === true, JSON.stringify(r.json));
  const pendNew = ((RESEND.sent.at(-1) || {}).text || "").match(/https:\/\/sona\.test\.invalid(\/api\/slp\/team\/accept\?token=[\w%-]+)/)?.[1];
  const pOld = await call(R.teamAccept, "GET", links[PEND]);
  const pNew = await call(R.teamAccept, "GET", pendNew);
  ok("…and the new link retires the old one: only the newest email's link works (18 Nov 2026)",
    /err=expired$/.test(pOld.location || "") && pNew.status === 200 && /Join your clinic/.test(pNew.text) &&
    !KV.K.has("slpteaminv:" + A.hashToken(decodeURIComponent(links[PEND].split("token=")[1]))), JSON.stringify([pOld.location, pNew.status]));
  {
    const TM = L("lib/team.ts");
    const tok = decodeURIComponent(pendNew.split("token=")[1]);
    const flaky = async (cmd) => (cmd[0] === "HGET" ? undefined : kvExec(cmd));
    let threw = false;
    try { await TM.acceptInvite(tok, flaky); } catch (e) { threw = e instanceof C.StoreUnavailable; }
    ok("a store that stops answering part-way through Join spends nothing: the link still works (it used to be spent, and called expired)",
      threw && KV.K.has("slpteaminv:" + A.hashToken(tok)) && (await call(R.teamAccept, "GET", pendNew)).status === 200);
  }
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "add", email: ZOE } });
  ok("…and adding someone already on the clinic says so", r.status === 409 && /already/.test(r.json.error), JSON.stringify(r.json));
  ok("…and a refused add spends none of the day's invite emails (the one re-send did)", sentToday() === spentBefore + 1, sentToday() + " vs " + spentBefore);
  for (let i = 0; i < 20; i++) hash("slpteam:" + OWN).delete("filler" + i + "@brightsteps.example");
  const dk = "slpteammail:" + OWN + ":" + T;
  const had = KV.K.get(dk);
  KV.K.set(dk, "30");
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "add", email: "one.more@brightsteps.example" } });
  ok("thirty invite emails a day per owner, then 429", r.status === 429 && /30 invites today/.test(r.json.error) && !KV.H.get("slpteam:" + OWN).has("one.more@brightsteps.example"), JSON.stringify(r.json));
  KV.K.set(dk, had || "0");
  const LOOSE = "loose@riverside-schools.org";
  seedAcct(LOOSE, { terms: C.PRO_TERMS, code: "loose-k4", familyKey: "LOOSEKY2" });
  r = await call(R.team, "POST", "/api/slp/team", { as: LOOSE, body: { action: "add", email: "x@y.example" } });
  ok("a clinician with no Sona Clinic cannot add anyone (403), and writes nothing", r.status === 403 && !r.json.needPlan && !KV.H.has("slpteam:" + LOOSE), JSON.stringify(r.json));

  // Leaving or removal ends team access only.
  r = await call(R.team, "POST", "/api/slp/team", { as: BETH, body: { action: "leave" } });
  ok("a member who leaves is off the team at once, and still covered",
    r.status === 200 && r.json.left === true && !KV.H.get("slpteam:" + OWN).has(BETH) && !KV.K.has("slpteam-of:" + BETH) &&
    (await C.covered(BETH, { kv, stripe: client })) && (await C.dashboardOpen(BETH, { kv, stripe: client })));
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "remove", email: NEWM } });
  ok("the owner removes a member: off the team, the member's own key gone, and their coverage preserved",
    r.status === 200 && r.json.removed === true && !KV.K.has("slpteam-of:" + NEWM) && (await C.covered(NEWM, { kv, stripe: client })) &&
    (await C.dashboardOpen(NEWM, { kv, stripe: client })), JSON.stringify(r.json));
  KV.K.set("slpteam-of:" + PEND, OWN2);
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "remove", email: PEND } });
  ok("…removing touches the member's key only when it names THIS owner", r.status === 200 && KV.K.get("slpteam-of:" + PEND) === OWN2);
  KV.K.delete("slpteam-of:" + PEND);

  // ── the plan ends ──
  const LATE = "late@brightsteps.example";
  await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "add", email: LATE } });
  const lateLink = ((RESEND.sent.at(-1) || {}).text || "").match(/https:\/\/sona\.test\.invalid(\/api\/slp\/team\/accept\?token=[\w%-]+)/)?.[1];
  S.subs.get("sub_olivia_clinic").status = "canceled";
  KV.K.delete("slpplan-clinic:" + OWN);
  {
    // 18 Nov 2026 (review): an invite opened after the owner's plan ended
    // joined them anyway, and told them so, to a plan their dashboard never
    // showed (no member card, no Leave). Now it says the plan is off, and the
    // link stays good in case the owner turns it back on.
    const g = await call(R.teamAccept, "GET", lateLink);
    const p = await call(R.teamAccept, "POST", lateLink);
    ok("an invite opened after the owner's plan ended joins nobody: the page says the team is unavailable, and the link stays good",
      g.status === 200 && /This clinic team isn&#39;t available right now/.test(g.text) && !/<form/.test(g.text) && p.status === 200 && /isn&#39;t available right now/.test(p.text) &&
      !KV.K.has("slpteam-of:" + LATE) && JSON.parse(KV.H.get("slpteam:" + OWN).get(LATE)).state === "invited" &&
      KV.K.has("slpteaminv:" + JSON.parse(KV.H.get("slpteam:" + OWN).get(LATE)).inv), JSON.stringify([g.status, p.status]));
  }
  ok("when the owner's plan ends, members retain free access",
    (await C.covered(ZOE, { kv, stripe: client })) && (await C.dashboardOpen(ZOE, { kv, stripe: client })) && (await C.clinicStatus(ZOE, { kv, stripe: client })).role === null);
  r = await call(R.team, "GET", "/api/slp/team", { as: OWN });
  ok("…the owner still sees their team (role owner, active false), with no numbers for anyone else",
    r.json.role === "owner" && r.json.active === false && r.json.rows.filter((x) => !x.you).every((x) => x.children === null && x.practicedWeek === null), JSON.stringify(r.json));
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN, body: { action: "remove", email: ZOE } });
  ok("…and removing a clinician still works with the plan lapsed", r.status === 200 && r.json.removed === true && !KV.K.has("slpteam-of:" + ZOE), JSON.stringify(r.json));

  S.subs.delete("sub_second_clinic");
  r = await call(R.plan, "GET", "/api/slp/plan", { as: OWN });
  ok("a former owner receives no offer after the clinic lapses", r.json.active && !r.json.clinic.offer && !r.json.pro.offer);
  const team = noComments(read("app/api/slp/team/route.ts")) + noComments(read("app/api/slp/team/accept/route.ts"));
  ok("the team routes act for the SESSION's email only, rate limited; the view never sorts by a count",
    /liveSession\(readSession\(req\)\)/.test(noComments(read("app/api/slp/team/route.ts"))) && /rateLimit\(req, \{ key: "slpteam-read"/.test(team) && /rateLimit\(req, \{ key: "slpteam"/.test(team) &&
    !/searchParams\.get\("email"\)|healLegacyRoster/.test(team + noComments(read("lib/team.ts"))) && !/sort\([^)]*(children|practicedWeek)/.test(noComments(read("lib/team.ts"))));
}

// ═════════════════════════ SONA CLINIC HIDDEN (Travis, 18 Nov 2026: "hide it for now") ═════════════════════════
// The Clinic switch controls new team invitations only. No setting enables
// checkout, changes individual access or restricts leaving a team.
{
  const kv = async (cmd) => kvExec(cmd);
  const lib = read("lib/caseload.ts");
  ok("the switch ships OFF in lib/caseload (export const CLINIC_ON = false)", C.CLINIC_ON === false && /\nexport const CLINIC_ON = false;\n/.test(lib));
  const forHtml = read("public/for-slps.html");
  ok("/plans has no checkout, trial, or Clinic switch", !/CLINIC_ON|Sona Pro|\/api\/slp\/(?:checkout|buy)|free trial/.test(forHtml));
  const prevNode = process.env.NODE_ENV;
  process.env.SONA_CLINIC_FORCE = "1"; process.env.NODE_ENV = "production";
  const prodForced = C.clinicOn();
  if (prevNode === undefined) delete process.env.NODE_ENV; else process.env.NODE_ENV = prevNode;
  ok("the test seam: SONA_CLINIC_FORCE=1 turns it on off production only; a production build ignores it",
    C.clinicOn() === true && prodForced === false);
  process.env.SONA_CLINIC_FORCE = "0";
  ok("with the force off, clinicOn() is the constant: off", C.clinicOn() === false);

  const HID = "hidden.check@brightsteps.example";
  seedAcct(HID, { terms: C.PRO_TERMS, code: "hidden-k4", familyKey: "HIDDENK2", name: "Hana Hidden" });
  // the checkout: refused before Stripe or the store is asked, nothing created
  const before = S.calls.length;
  const kvBefore = KV.log.length;
  let r = await call(R.plan, "POST", "/api/slp/plan", { as: HID, body: { plan: "clinic" } });
  ok("legacy Clinic checkout is retired", r.status === 410 && r.json.retired && !r.json.url);
  ok("…and nothing is created: no Stripe call, no plan or team key written",
    S.calls.length === before && !KV.log.slice(kvBefore).some((c) => /^(SET|HSET|HSETNX)$/.test(String(c[0])) && /^(slpplan|slpteam)/.test(String(c[1]))), JSON.stringify(S.calls.slice(before)));
  r = await call(R.plan, "GET", "/api/slp/plan", { as: HID });
  const cb = (r.json && r.json.clinic) || {};
  ok("GET /api/slp/plan offers no Clinic: clinic.on false, clinic.offer false, and no name, price, seats or trial in it",
    r.status === 200 && cb.on === false && cb.offer === false && cb.role === null &&
    !("name" in cb) && !("price" in cb) && !("per" in cb) && !("seats" in cb) && !("trialDays" in cb) && !("trialAvailable" in cb), JSON.stringify(cb));
  ok("no reference to a sales plan or trial", !/Sona Clinic|Sona Pro|trial|price|\$/i.test(JSON.stringify(r.json)));
  r = await call(R.roster, "GET", "/api/slp", { as: HID });
  ok("an account without a plan always opens", r.status === 200 && r.json.ok);
  r = await call(R.self, "POST", "/api/slp/self", { as: HID, body: { action: "send" } });
  ok("the clinician can send a phone link too", r.status === 200 && r.json.sent);
  // the team: no invitation, every removal still works
  RESEND.sent.length = 0;
  const kvT = KV.log.length;
  r = await call(R.team, "POST", "/api/slp/team", { as: HID, body: { action: "add", email: "colleague@brightsteps.example" } });
  ok("no Sona Clinic invitation can be sent: add is refused, no email, no team row",
    r.status === 403 && r.json.unavailable === true && r.json.error === "Sona Clinic isn't available right now." && RESEND.sent.length === 0 &&
    !KV.log.slice(kvT).some((c) => /^slpteam/.test(String(c[1] || ""))), JSON.stringify(r.json));
  // a team that somehow exists (made while it was on) still loses a member on request
  const OWN2 = "owner.dormant@brightsteps.example", MEM2 = "member.dormant@brightsteps.example";
  seedAcct(OWN2, { terms: C.PRO_TERMS, code: "dormant-k4", familyKey: "DORMANT2", name: "Dora Owner" });
  seedAcct(MEM2, { terms: C.PRO_TERMS, code: "dmember-k4", familyKey: "DMEMBER2", name: "Max Member" });
  KV.K.set("slpplan-clinic:" + OWN2, JSON.stringify({ sub: "sub_dormant", customer: "cus_dormant", status: "active", periodEnd: nowS() + 20 * 86400, cancelAtPeriodEnd: false, checkedAt: Date.now() }));
  hash("slpteam:" + OWN2).set(MEM2, JSON.stringify({ state: "active", addedAt: iso(), acceptedAt: iso() }));
  KV.K.set("slpteam-of:" + MEM2, OWN2);
  ok("a Clinic plan that exists is still honoured while hidden: its member's dashboard is open", await C.dashboardOpen(MEM2, { kv, stripe: client }) === true);
  r = await call(R.plan, "GET", "/api/slp/plan", { as: MEM2 });
  ok("legacy clinic membership is still reported, with no offer or price", r.json.clinic.role === "member" && !r.json.clinic.offer && !r.json.clinic.price);
  r = await call(R.team, "POST", "/api/slp/team", { as: OWN2, body: { action: "remove", email: MEM2 } });
  ok("…and removing a clinician still works", r.status === 200 && r.json.removed === true && !KV.H.get("slpteam:" + OWN2).has(MEM2), JSON.stringify(r.json));
  hash("slpteam:" + OWN2).set(MEM2, JSON.stringify({ state: "active", addedAt: iso(), acceptedAt: iso() }));
  KV.K.set("slpteam-of:" + MEM2, OWN2);
  r = await call(R.team, "POST", "/api/slp/team", { as: MEM2, body: { action: "leave" } });
  ok("…and so does leaving", r.status === 200 && r.json.left === true && !KV.K.has("slpteam-of:" + MEM2), JSON.stringify(r.json));

  // the Terms, rendered: no Clinic while it is off, every Clinic paragraph back with the switch
  const React = require(path.join(ROOT, "node_modules/react"));
  const { renderToStaticMarkup } = require(path.join(ROOT, "node_modules/react-dom/server"));
  const renderTerms = () => {
    const file = path.join(ROOT, "app/terms/page.tsx");
    const mod = { exports: {} };
    const js = ts.transpileModule(readFileSync(file, "utf8"), { fileName: file, compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true, jsx: ts.JsxEmit.ReactJSX } }).outputText;
    const req = (s) => s === "@/app/components/BackLink" ? { __esModule: true, default: () => null }
      : s.startsWith("@/") ? loadTs(path.join(ROOT, s.slice(2) + ".ts"))
      : s.startsWith("react") ? require(path.join(ROOT, "node_modules", s))
      : require(s);
    new Function("require", "module", "exports", js)(req, mod, mod.exports);
    return renderToStaticMarkup(React.createElement(mod.exports.default)).replace(/<[^>]+>/g, " ").replace(/&#x27;/g, "'").replace(/&amp;/g, "&").replace(/\s+/g, " ");
  };
  let terms = "";
  try { terms = renderTerms(); } catch (e) { terms = "(render failed: " + (e && e.message) + ")"; }
  const freeTerms = t => /Free access for clinicians and families/.test(t) &&
    /Free for you and every family you work with\./.test(t) && /hello@speaksona.com/.test(t) &&
    /What the practice owner sees/.test(t) && !/Sona Pro|Sona Clinic|Settings → Manage billing/.test(t);
  ok("the Terms cover free access, support and owner privacy", freeTerms(terms), terms.slice(0, 140));
  process.env.SONA_CLINIC_FORCE = "1";
  try { terms = renderTerms(); } catch (e) { terms = "(render failed: " + (e && e.message) + ")"; }
  ok("enabling Clinic never changes free terms", freeTerms(terms));
}

// ═════════════════════════ the founder's view ═════════════════════════
{
  const list = await F.readClinicians();
  const by = Object.fromEntries(list.map((c) => [c.email, c]));
  ok("readClinicians says who has a work email", by["gmailslp@gmail.com"].workEmail === "no" && by["unpaid@riverside-schools.org"].workEmail === "yes");
  ok("…who asked for access, and whether it was approved",
    by["gmailslp@gmail.com"].accessRequested === "" && by["gmailslp@gmail.com"].approved === "yes" && by["unpaid@riverside-schools.org"].approved === "no");
  ok("…and how the caseload is covered: paid, grandfathered or none",
    by["gf@clinic.org"].caseload === "grandfathered" && by["buyer@riverside-schools.org"].caseload === "paid" && by["unpaid@riverside-schools.org"].caseload === "none", JSON.stringify([by["gf@clinic.org"], by["buyer@riverside-schools.org"]].map((c) => c.caseload)));
  ok("…and never lists a plan mirror or an access record as if it were an account",
    !list.some((c) => /^slp(plan|plan-self|access|self):/.test(c.email)) && list.every((c) => c.email.includes("@")));
  ok("…and their own Premium: free where it was promised, paid from Stripe's mirror, the older plan, or none",
    by["gf@clinic.org"].own === "free" && by["gmailslp@gmail.com"].own === "free" && by["workonly@riverside-schools.org"].own === "paid" && by["newbie@riverside-schools.org"].own === "none" &&
    by["legacy@riverside-schools.org"].own === "older plan" && by["addon@riverside-schools.org"].own === "none", JSON.stringify(["gf@clinic.org", "gmailslp@gmail.com", "workonly@riverside-schools.org", "newbie@riverside-schools.org", "legacy@riverside-schools.org", "addon@riverside-schools.org"].map((e) => by[e] && by[e].own)));
  ok("…with an Approve only for a 24–29 Sep free-mail account not yet approved",
    by["early@gmail.com"].canApprove === "no" && by["gmailslp@gmail.com"].canApprove === "no" && by["workonly@riverside-schools.org"].canApprove === "no" &&
    list.filter((c) => c.canApprove === "yes").every((c) => /@gmail\.com$/.test(c.email)), JSON.stringify(list.filter((c) => c.canApprove === "yes").map((c) => c.email)));

  const page = read("public/leads.html");
  const code = noComments(page);
  ok("/leads.html shows Work email, Access requested, Own Premium and Caseload columns",
    /\["workEmail", "Work email"\]/.test(code) && /\["accessRequested", "Access requested"\]/.test(code) && /\["approve", "Own Premium"\]/.test(code) && /\["caseload", "Caseload"\]/.test(code));
  ok("…with an Approve button that calls /api/founders/approve with the founder key in a header",
    /data-approve=/.test(code) && /fetch\("\/api\/founders\/approve"/.test(code) && /"x-founder-key": \(\$\("key"\)\.value/.test(code));
  ok("…offered only to someone without a work email who is not yet approved",
    /if \(r\.workEmail === "yes"\) return/.test(code) && /if \(r\.approved === "yes"\) return/.test(code));
  ok("…and the page is still noindex and tracker-free", /name="robots" content="noindex/.test(page) && !/pixel\.js|analytics\.js|fbevents|posthog/.test(page));
}

// ═════════════════════════ /leads.html in a browser: the Approve button ═════════════════════════
{
  let browser = null;
  try {
    const { chromium, launchOpts } = await import("./_env.mjs");
    browser = await chromium.launch(launchOpts());
    const page = await browser.newPage();
    const approvals = [];
    let loads = 0;
    const row = (o) => ({ name: "", clinic: "", createdAt: iso(), source: "", inCrm: "yes", accessRequested: "", approved: "no", ...o });
    await page.route("**/*", async (route) => {
      const u = new URL(route.request().url());
      const json = (o) => route.fulfill({ status: 200, contentType: "application/json", body: JSON.stringify(o) });
      if (u.pathname === "/leads.html") return route.fulfill({ status: 200, contentType: "text/html", body: read("public/leads.html") });
      if (u.pathname === "/api/founders/leads") {
        loads++;
        // newest first, as the ledger returns them
        const lead = (email, role, at) => ({ email, role, at, source: "for-slps", kit: "added" });
        return json({ ok: true, leads: [
          lead("dad@gmail.com", "", "2026-09-26T09:00:00Z"),          // came back through the app: keeps "parent"
          lead("app@gmail.com", "", "2026-09-26T08:00:00Z"),          // the app only: never asked
          lead("rachel@clinic.org", "slp", "2026-09-26T07:00:00Z"),
          lead("mom@gmail.com", "parent", "2026-09-26T06:00:00Z"),
          lead("dad@gmail.com", "parent", "2026-09-25T22:00:00Z"),
          lead("aunt@gmail.com", "other", "2026-09-25T20:00:00Z"),
          lead("early@gmail.com", "parent", "2026-09-25T19:00:00Z"),  // before the page changed
        ], clinicians: [
          row({ email: "asked@gmail.com", workEmail: "no", accessRequested: iso(), approved: loads > 1 ? "yes" : "no", caseload: "none" }),
          row({ email: "school@district.k12.ca.us", clinicianRole: "slpa", workSetting: "school", workEmail: "yes", caseload: "paid" }),
          row({ email: "early@clinic.org", workEmail: "yes", caseload: "grandfathered" }),
        ] });
      }
      if (u.pathname === "/api/founders/approve") {
        approvals.push({ key: route.request().headers()["x-founder-key"], body: route.request().postDataJSON() });
        return json({ ok: true, email: "asked@gmail.com", approved: true });
      }
      return route.fulfill({ status: 404, body: "" });
    });
    await page.goto("http://leads.test.invalid/leads.html");
    await page.fill("#key", "founder-key-for-tests");
    await page.click("#go");
    await page.waitForSelector("#tSlp button[data-approve]", { timeout: 5000 });
    const heads = await page.$$eval("#tSlp th", (ths) => ths.map((t) => t.textContent));
    const buttons = await page.$$eval("#tSlp button[data-approve]", (bs) => bs.map((b) => b.getAttribute("data-approve")));
    const cells = await page.$$eval("#tSlp tr", (trs) => trs.map((tr) => tr.textContent));
    ok("the clinicians table in the browser has Work email, Access requested, Own Premium and Caseload",
      ["Work email", "Access requested", "Own Premium", "Caseload"].every((h) => heads.includes(h)), heads.join("|"));
    const detailColumns = ["Role", "Work setting"];
    const detailCells = await page.$$eval("#tSlp tr", (rows, indexes) =>
      rows.slice(1).map((row) => indexes.map((index) => row.querySelectorAll("td")[index]?.textContent)),
      detailColumns.map((heading) => heads.indexOf(heading)));
    const expectedDetails = JSON.stringify([["", ""], ["slpa", "school"], ["", ""]]);
    ok("the founder's table shows role and work setting and leaves older rows blank",
      JSON.stringify(detailCells) === expectedDetails, JSON.stringify(detailCells));
    const download = page.waitForEvent("download", { timeout: 5000 });
    await page.click("#csvSlp");
    const csv = readFileSync(await (await download).path(), "utf8").split("\n");
    const csvHeads = csv[0].split(",");
    const csvIndexes = detailColumns.map((heading) => csvHeads.indexOf(heading));
    ok("the clinician CSV includes the same role, work setting and blank defaults",
      csvIndexes.every((i) => i >= 0) &&
      JSON.stringify(csv.slice(1).map((row) => csvIndexes.map((index) => row.split(",")[index]))) === expectedDetails,
      csv[0]);
    ok("…an Approve button only for the free-mail clinician who is not yet approved", JSON.stringify(buttons) === JSON.stringify(["asked@gmail.com"]), JSON.stringify(buttons));
    ok("…and the caseload column reads paid / grandfathered / none", cells.some((c) => /paid/.test(c)) && cells.some((c) => /grandfathered/.test(c)) && cells.some((c) => /none/.test(c)));
    // Travis, 26 Sep 2026: "how many leads since we changed the landing page?
    // and how many chose slp v parent". Each person once, with their answer.
    const since = await page.evaluate(() => ["sAll", "sSlp", "sParent", "sOther"].map((id) => document.getElementById(id).textContent)
      .concat(document.getElementById("sNone").hidden ? "" : document.getElementById("sNone").textContent));
    ok("since the new landing page: five people, one therapist, two parents, one other, and the one the app never asked",
      JSON.stringify(since.slice(0, 4)) === JSON.stringify(["5", "1", "2", "1"]) && /Of these, 1 came from the app/.test(since[4]), JSON.stringify(since));
    await page.click("#tSlp button[data-approve]");
    await page.waitForFunction(() => document.getElementById("approveMsg").textContent.indexOf("Approved") === 0, null, { timeout: 5000 });
    await page.waitForFunction(() => !document.querySelector("#tSlp button[data-approve]"), null, { timeout: 5000 });
    ok("pressing Approve posts { email } to /api/founders/approve with the founder key in the header",
      approvals.length === 1 && approvals[0].key === "founder-key-for-tests" && JSON.stringify(approvals[0].body) === JSON.stringify({ email: "asked@gmail.com" }), JSON.stringify(approvals));
    ok("…then reloads from the server, and the row reads approved", loads === 2 && (await page.$$eval("#tSlp td.ok", (tds) => tds.map((t) => t.textContent))).includes("approved"));
  } catch (e) {
    ok("the founder page runs in a browser", false, e && e.message);
  } finally {
    if (browser) await browser.close();
  }
}

// ═════════════════════════ source contracts ═════════════════════════
{
  const lib = noComments(read("lib/caseload.ts"));
  ok("the plan mirrors live under slpplan:, slpplan-self:, slpplan-pro: and slpplan-clinic:, access under slpaccess:, own-phone tokens under slpself:",
    /"slpplan-self:" : kind === "pro" \? "slpplan-pro:" : kind === "clinic" \? "slpplan-clinic:" : "slpplan:"\) \+/.test(lib) && /"slpaccess:" \+/.test(lib) && /"slpself:" \+/.test(lib));
  ok("…and a Sona Clinic team under slpteam: and slpteam-of:, never on the account or under slpacct:",
    /return "slpteam:" \+ norm\(owner\)/.test(lib) && /return "slpteam-of:" \+ norm\(member\)/.test(lib) && /"slpteaminv:" \+ hashToken\(token\)/.test(noComments(read("lib/team.ts"))) &&
    !/slpacct:/.test(noComments(read("lib/team.ts"))) && !/slpacct/.test(noComments(read("app/api/slp/team/route.ts"))));
  ok("no caseload key is ever written under the slpacct: prefix", !/"SET", "slpacct:/.test(lib) && !/"slpacct:" \+ [^;]*"SET"/.test(lib));
  const plan = noComments(read("app/api/slp/plan/route.ts"));
  ok("no clinician endpoint creates new sessions or trials",
    ["plan", "plan/portal", "checkout", "buy"].every(s => !/trial_period_days|sessions\.create|coupons\.create/.test(noComments(read("app/api/slp/" + s + "/route.ts")))));
  ok("the plan routes take the email from the SESSION, never the body or the query",
    [plan, noComments(read("lib/therapistAccess.ts")), noComments(read("app/api/slp/self/route.ts"))].every((s) => /readSession\(req\)/.test(s) && !/body\.email|searchParams\.get\("email"\)/.test(s)));
  const restore = read("app/api/subscription/route.ts");
  ok("restore filters both clinician plans by their METADATA", /!isClinicianPlan\(s\.metadata\)/.test(restore));
  const redeem = noComments(read("app/api/slp/redeem/route.ts"));
  ok("redeem picks its cap from covered(owner): none when covered, REDEEM_CAP (60) otherwise",
    /const cap = isCovered \? Infinity : REDEEM_CAP;/.test(redeem) && /const REDEEM_CAP = 60;/.test(redeem) && /n > cap/.test(redeem) && !/COVERED_REDEEM_CAP/.test(noComments(redeem)));
  ok("…and spends the own-phone token with GETDEL only after the cap", redeem.indexOf('"GETDEL"') > redeem.indexOf("n > cap"));
  const register = (s) => !/\b(accuracy|score|adherence|therapy|treatment|diagnos\w*)\b/i.test(s);
  ok("no evaluation register in the new routes or the parent/own-phone emails",
    ["app/api/slp/plan/route.ts", "app/api/slp/plan/portal/route.ts", "app/api/slp/covered/route.ts", "app/api/slp/self/route.ts", "lib/caseload.ts"].every((f) => register(noComments(read(f)))) &&
    register(read("lib/slpAuth.ts").slice(read("lib/slpAuth.ts").indexOf("export async function sendParentInviteEmail"))));
  ok("copy says every family, never \"unlimited\"", !/unlimited/i.test(noComments(read("lib/slpAuth.ts")) + plan));
  ok("the suite is registered in run-all, beside the SLP API suite", /"caseloadtest\.mjs",/.test(read("tests/run-all.mjs")));
}

// Historical purchases can still be completed, retried and linked safely.
{
  let r;
  const nb = "newbuyer@brightsteps.example";
  const ne = "noemailbuyer@brightsteps.example";
  mkSub("sub_ne_pro", { plan: "slp-pro", status: "trialing", interval: "month" });
  S.subs.get("sub_ne_pro").metadata.from = "plans";
  S.sessions.set("cs_test_noemailpaid001", { id: "cs_test_noemailpaid001", status: "complete", metadata: { plan: "slp-pro", from: "plans" },
    customer_details: { email: " NoEmailBuyer@BrightSteps.example " }, subscription: "sub_ne_pro" });
  RESEND.sent.length = 0;
  r = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "cs_test_noemailpaid001" } });
  ok("…and back from Stripe the email its page asked for becomes the owner: stamped on the subscription, the plan stored, ONE sign-in email",
    r.status === 200 && r.json.activated === true && r.json.sent === true && r.json.trial === true &&
    S.subs.get("sub_ne_pro").metadata.slp === ne && S.subs.get("sub_ne_pro").metadata.from === "plans" && (storedPro(ne) || {}).sub === "sub_ne_pro" &&
    RESEND.sent.length === 1 && JSON.stringify(RESEND.sent[0].to) === JSON.stringify([ne]), JSON.stringify([r.json, S.subs.get("sub_ne_pro").metadata]));
  const stamps = count((c) => c[0] === "subscriptions.update" && c[1] === "sub_ne_pro");
  r = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "cs_test_noemailpaid001" } });
  ok("…a reload stamps nothing again and sends no second email", r.json.sent === true && RESEND.sent.length === 1 &&
    count((c) => c[0] === "subscriptions.update" && c[1] === "sub_ne_pro") === stamps, JSON.stringify(r.json));
  // (its sign-in link is not the one the checks below read)
  for (const k of [...KV.K.keys()]) if (k.startsWith("slptok:")) KV.K.delete(k);

  // the paid return: the plan stored, ONE sign-in email, with the referral riding the sign-up
  mkSub("sub_nb_pro", { slp: nb, plan: "slp-pro", status: "active", interval: "month" });
  S.sessions.set("cs_test_buynowpaid0001", { id: "cs_test_buynowpaid0001", status: "complete", metadata: { plan: "slp-pro", slp: nb, from: "plans", ref: "abcd2345" }, subscription: "sub_nb_pro" });
  RESEND.sent.length = 0;
  r = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "cs_test_buynowpaid0001" } });
  const mail = RESEND.sent[0] || {};
  ok("an old paid receipt still stores its plan and sends one free sign-in link",
    r.status === 200 && r.json.activated === true && r.json.sent === true && (storedPro(nb) || {}).sub === "sub_nb_pro" &&
    RESEND.sent.length === 1 && JSON.stringify(mail.to) === JSON.stringify([nb]) && /\/api\/slp\/auth\/verify\?token=/.test(mail.html || "") && /Free for you and every family you work with\./.test((mail.html || "") + (mail.text || "")),
    JSON.stringify([r.json, mail.to, mail.subject]));
  const tokKey = [...KV.K.keys()].find((k) => k.startsWith("slptok:") && String(KV.K.get(k)).startsWith("free-dashboard:"));
  const pend = tokKey ? A.readFreeDashboardSignup(String(KV.K.get(tokKey))) : null;
  ok("…its link is the sign-up door's, carrying the referral code to the account it will make", !!pend && pend.email === nb && pend.ref === "abcd2345" && pend.source === "plans-checkout", JSON.stringify(pend));
  ok("…and its mark is the subscription's (shared with Stripe's webhook), kept as sent", KV.K.get("slpbuymail:sub_nb_pro") === "sent");
  r = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "cs_test_buynowpaid0001" } });
  ok("…and a reload sends no second email, and still says it went", r.status === 200 && r.json.sent === true && RESEND.sent.length === 1, JSON.stringify(r.json));
  ok("…and says whether it was a free trial (Meta's StartTrial) or a charge (Purchase)", r.json.trial === false, JSON.stringify(r.json));
  // a checkout #317's /api/slp/buy opened before this build (`source: plans`,
  // back at ?bought=) is answered the same way
  const ob = "oldbuy@brightsteps.example";
  mkSub("sub_ob_pro", { slp: ob, plan: "slp-pro", status: "trialing", interval: "month" });
  S.sessions.set("cs_test_oldbuypaid0001", { id: "cs_test_oldbuypaid0001", status: "complete", metadata: { plan: "slp-pro", slp: ob, source: "plans" }, subscription: "sub_ob_pro" });
  RESEND.sent.length = 0;
  r = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "cs_test_oldbuypaid0001" } });
  ok("a checkout from #317's first cut (source: plans) is stored and gets its one sign-in email, as a free trial",
    r.status === 200 && r.json.sent === true && r.json.trial === true && (storedPro(ob) || {}).sub === "sub_ob_pro" && RESEND.sent.length === 1, JSON.stringify(r.json));
  // the email did not go: said so, the mark given back, and the next ask sends it
  const nf = "mailfail@brightsteps.example";
  mkSub("sub_nf_pro", { slp: nf, plan: "slp-pro", status: "trialing", interval: "month" });
  S.sessions.set("cs_test_buynowfail0001", { id: "cs_test_buynowfail0001", status: "complete", metadata: { plan: "slp-pro", slp: nf, from: "plans" }, subscription: "sub_nf_pro" });
  RESEND.sent.length = 0; RESEND.status = 500; RESEND.body = JSON.stringify({ message: "down (test)" });
  r = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "cs_test_buynowfail0001" } });
  RESEND.status = 200; RESEND.body = "{}";
  ok("a sign-in email that did not go is said so (sent: false, retry), and its mark is given back",
    r.status === 200 && r.json.activated === true && r.json.sent === false && r.json.retry === true && !KV.K.has("slpbuymail:sub_nf_pro"), JSON.stringify(r.json));
  const sentBefore = RESEND.sent.length;
  r = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "cs_test_buynowfail0001" } });
  ok("…so the next ask sends it, once", r.status === 200 && r.json.sent === true && RESEND.sent.length === sentBefore + 1 && KV.K.get("slpbuymail:sub_nf_pro") === "sent", JSON.stringify(r.json));
  // another request sending it this moment (Stripe's webhook): not sent twice, asked again
  const nw2 = "busybuyer@brightsteps.example";
  mkSub("sub_busy_pro", { slp: nw2, plan: "slp-pro", status: "active", interval: "month" });
  S.sessions.set("cs_test_buynowbusy0001", { id: "cs_test_buynowbusy0001", status: "complete", metadata: { plan: "slp-pro", slp: nw2, from: "plans" }, subscription: "sub_busy_pro" });
  KV.K.set("slpbuymail:sub_busy_pro", "someoneelse"); RESEND.sent.length = 0;
  r = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "cs_test_buynowbusy0001" } });
  ok("while another request is sending it, nothing is sent and the page is told to ask again, the other's mark untouched",
    r.status === 200 && r.json.sent === false && r.json.retry === true && RESEND.sent.length === 0 && KV.K.get("slpbuymail:sub_busy_pro") === "someoneelse", JSON.stringify(r.json));
  KV.K.delete("slpbuymail:sub_busy_pro");
  // not ours to answer: a dashboard checkout, an unfinished one, a made-up id
  S.sessions.set("cs_test_dashboardbuy01", { id: "cs_test_dashboardbuy01", status: "complete", metadata: { plan: "slp-pro", slp: nb }, subscription: "sub_nb_pro" });
  S.sessions.set("cs_test_buynowopen0001", { id: "cs_test_buynowopen0001", status: "open", metadata: { plan: "slp-pro", slp: nb, from: "plans" }, subscription: "sub_nb_pro" });
  const dash = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "cs_test_dashboardbuy01" } });
  const open = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "cs_test_buynowopen0001" } });
  const junk = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "nope" } });
  ok("a checkout not made by /plans, one not finished, or a made-up id sends nothing", dash.status === 404 && open.status === 409 && junk.status === 400 && RESEND.sent.length === 0,
    JSON.stringify([dash.status, open.status, junk.status]));

}

{
  const body = { offer: "cyber-annual-2026" };
  // The annual offer charges immediately. A completed Checkout Session alone
  // cannot announce a purchase or send the paid welcome while funds are pending.
  const buyer = "annualreturn@brightsteps.example";
  const metadata = { plan: "slp-pro", from: "plans", offer: body.offer };
  const sid = "cs_test_annual_finalization";
  const sub = mkSub("sub_annual_finalization", { interval: "year", plan: "slp-pro" });
  sub.metadata = { ...metadata };
  const session = { id: sid, status: "complete", payment_status: "unpaid", metadata, subscription: sub.id, customer_details: { email: buyer } };
  S.sessions.set(sid, session);
  const finish = () => call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: sid } });
  RESEND.sent.length = 0;
  let result = await finish();
  ok("pending annual funds grant nothing, send no paid welcome and can be checked again",
    result.json.pending === true && result.json.retry === true && !result.json.activated &&
    !storedPro(buyer)?.sub && !sub.metadata.slp && RESEND.sent.length === 0, JSON.stringify(result.json));
  session.payment_status = "paid";
  sub.status = "incomplete";
  result = await finish();
  ok("a paid annual checkout waits for the subscription to become active",
    result.json.pending === true && !result.json.activated && !storedPro(buyer)?.sub && RESEND.sent.length === 0, JSON.stringify(result.json));
  sub.status = "canceled";
  result = await finish();
  ok("an old paid return for a canceled annual subscription stops without confirming a new purchase",
    result.json.ended === true && !result.json.retry && !result.json.activated && !storedPro(buyer)?.sub && RESEND.sent.length === 0, JSON.stringify(result.json));
  sub.status = "active";
  sub.cancel_at_period_end = true;
  sub.items.data[0].current_period_end = nowS() - 1;
  result = await finish();
  ok("a scheduled annual cancellation past its paid-through date sends no paid welcome",
    result.json.ended === true && !result.json.activated && !storedPro(buyer)?.sub && RESEND.sent.length === 0, JSON.stringify(result.json));
  session.status = "expired";
  session.payment_status = "unpaid";
  result = await finish();
  ok("an expired anonymous annual checkout gives a terminal answer without claiming an inbox",
    result.status === 410 && result.json.ended === true && !result.json.activated && !result.json.retry && !sub.metadata.slp, JSON.stringify(result.json));
  session.status = "complete";
  session.payment_status = "paid";
  sub.items.data[0].current_period_end = nowS() + 86400;
  result = await finish();
  const repeat = await finish();
  ok("once the annual payment and plan are active, including a future cancellation, the returning buyer gets one sign-in email",
    result.json.activated === true && result.json.trial === false && repeat.json.sent === true && storedPro(buyer)?.sub === sub.id &&
    sub.metadata.slp === buyer && RESEND.sent.length === 1, JSON.stringify(result.json));
}

// Existing campaign purchases can still finish sign-in after the offer is removed.
{
  let r;
  ok("the discount campaign points to the free page", /\/plans/.test(read("public/discount.html")) && !/checkout/.test(read("public/discount.html")));
  const buyer = "discountbuyer@clinic.example";
  const sub = mkSub("sub_disc_login", { plan: "slp-pro", status: "active", interval: "month" });
  sub.metadata.from = "plans";
  sub.metadata.offer = "discount-2026";
  S.sessions.set("cs_test_disclogin0001", {
    id: "cs_test_disclogin0001", status: "complete", payment_status: "paid",
    metadata: { plan: "slp-pro", from: "plans", offer: "discount-2026" },
    customer_details: { email: " DiscountBuyer@Clinic.example " },
    subscription: "sub_disc_login",
  });
  for (const k of [...KV.K.keys()]) if (k.startsWith("slptok:")) KV.K.delete(k);
  RESEND.sent.length = 0;
  r = await call(R.buyDone, "POST", "/api/slp/checkout/done", { body: { session: "cs_test_disclogin0001" } });
  const mail = RESEND.sent[0] || {};
  const tok = /\/api\/slp\/auth\/verify\?token=([^"&\s]+)/.exec(mail.html || "");
  const token = tok ? decodeURIComponent(tok[1]) : "";
  const hook = read("app/api/stripe/webhook/route.ts");
  ok("a /discount buyer gets the same sign-in email as /plans, once Stripe has their address",
    r.status === 200 && r.json.activated === true && r.json.sent === true && r.json.trial === false &&
    sub.metadata.slp === buyer && (storedPro(buyer) || {}).sub === "sub_disc_login" &&
    RESEND.sent.length === 1 && JSON.stringify(mail.to) === JSON.stringify([buyer]) &&
    /Free for you and every family you work with\./.test((mail.html || "") + (mail.text || "")) && /slp-login\.html/.test((mail.html || "") + (mail.text || "")) && !!token &&
    /md\.from === "plans" \|\| md\.source === "plans"\) && md\.plan === PRO_PLAN/.test(hook),
    JSON.stringify([r.json, mail.subject, sub.metadata]));
  const verify = L("app/api/slp/auth/verify/route.ts");
  const opened = await call(verify, "POST", "/api/slp/auth/verify?token=" + encodeURIComponent(token));
  let acct = null;
  try { acct = JSON.parse(KV.K.get("slpacct:" + buyer)); } catch { acct = null; }
  ok("opening that link makes the SLP account and signs them into the dashboard",
    opened.status === 303 && /\/slp\.html/.test(opened.location || "") && acct && acct.email === buyer && acct.terms === C.FREE_THERAPIST_TERMS &&
    /slp_session=/.test(opened.cookie || ""), JSON.stringify([opened.status, opened.location, acct && acct.terms]));
  const dash = await call(R.plan, "GET", "/api/slp/plan", { headers: { cookie: String(opened.cookie || "").split(";")[0] } });
  ok("that session finds Sona Pro already on, so the new account is not sent to buy a trial",
    dash.status === 200 && dash.json.dashboard && dash.json.dashboard.open === true && dash.json.pro && dash.json.pro.active === true,
    JSON.stringify(dash.json && { dash: dash.json.dashboard, pro: dash.json.pro && { active: dash.json.pro.active, status: dash.json.pro.status } }));

  // slp-login.html always asks for a code (wantCode). The same address gets
  // one, and typing it on that page opens the same dashboard.
  RESEND.sent.length = 0;
  const request = L("app/api/slp/auth/request/route.ts");
  const asked = await call(request, "POST", "/api/slp/auth/request", { body: { email: buyer, wantCode: true } });
  const loginMail = RESEND.sent[0] || {};
  const codeMatch = /Your sign-in code: (\d{3}) (\d{3})/.exec((loginMail.text || "") + "\n" + (loginMail.html || ""));
  const code = codeMatch ? codeMatch[1] + codeMatch[2] : "";
  ok("the sign-in page emails a 6-digit code for that same address",
    asked.status === 200 && asked.json.ok === true && asked.json.sent === true && /^\d{6}$/.test(code), JSON.stringify([asked.status, asked.json, loginMail.subject]));
  const codeRoute = L("app/api/slp/auth/code/route.ts");
  const typed = await call(codeRoute, "POST", "/api/slp/auth/code", { body: { email: buyer, code } });
  const again = await call(R.plan, "GET", "/api/slp/plan", { headers: { cookie: String(typed.cookie || "").split(";")[0] } });
  ok("typing that code on the sign-in page opens the same dashboard, with Sona Pro on",
    typed.status === 200 && typed.json.ok === true && /slp_session=/.test(typed.cookie || "") &&
    again.status === 200 && again.json.dashboard.open === true && again.json.pro.active === true,
    JSON.stringify([typed.status, typed.json, again.status]));
}

console.error = realErr;
console.log(fails ? fails + " FAILURES" : "ALL GREEN");
process.exit(fails ? 1 : 0);
