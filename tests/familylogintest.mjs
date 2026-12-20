// FAMLOGIN1: family logins (Travis, 14 Nov 2026). A clinician makes a
// username and password for a family on the SLP dashboard; the family types it
// into the Sona app (Log in, on setup's first screen) and is connected exactly
// as the clinician's link connects them, then asked the same sharing question.
// Travis's three calls, pinned here:
//   1. A login brings ACCESS + THE SLP LINK. Nothing about a child is stored
//      with it, and a new phone does not take over an old phone's child.
//   2. It is REUSABLE, and the PARENT CAN CHANGE the password in Settings;
//      from then on the clinician does not know it.
//   3. The dashboard is PHONE-FRIENDLY WEB, on the clinician's home screen
//      through its own manifest, opening in the browser (no App Store yet).
// And the walls the link already had: the same sign-up cap and counters, a
// ticket bound to the device's own child id, consent asked on the device,
// the clinician's code from the session, the password shown once and stored
// only as a salted scrypt hash.
//
// Part 1 runs the real routes (TypeScript, transpiled with the repo's own
// `typescript`, as caseloadtest does) against a fake store behind the same
// fetch kvCmd makes. Parts 2 and 3 drive the real pages against a mock API.
import { readFileSync, existsSync, statSync } from "node:fs";
import { createRequire } from "node:module";
import { createServer } from "node:http";
import { runInNewContext } from "node:vm";
import path from "node:path";
import { chromium, ROOT, OUT, launchOpts } from "./_env.mjs";

const require = createRequire(import.meta.url);
const ts = require("typescript");
const APP = ROOT.replace(/\/public$/, "");
const PUB = process.env.SONATEST_PUBLIC_ROOT || ROOT;
const { NextRequest } = require(path.join(APP, "node_modules/next/server"));

let checks = 0, fails = 0;
const ok = (n, p, extra) => { checks++; if (!p) fails++; console.log((p ? "PASS " : "FAIL ") + n + (p ? "" : "  → " + (typeof extra === "string" ? extra : JSON.stringify(extra)))); };
const read = (rel) => (existsSync(path.join(APP, rel)) ? readFileSync(path.join(APP, rel), "utf8") : "");
const noComments = (src) => src
  .replace(/<!--[\s\S]*?-->/g, " ")
  .replace(/\/\*[\s\S]*?\*\//g, " ")
  .replace(/(^|[^:"'])\/\/[^\n]*/g, "$1");
const REGISTER = /\b(accuracy|score|scores|adherence|therapy|treatment|diagnos\w*)\b/i;

// ═════════════════════════ part 1: the routes, for real ═════════════════════════
for (const k of ["KV_REST_API_URL", "KV_REST_API_TOKEN", "UPSTASH_REDIS_REST_URL", "UPSTASH_REDIS_REST_TOKEN", "SLP_AUTH_SECRET", "VERCEL_ENV", "STRIPE_SECRET_KEY", "RESEND_API_KEY", "GHL_API_TOKEN", "GHL_LOCATION_ID", "GHL_EMAIL_FROM"]) delete process.env[k];
const KV_URL = "https://kv.famlogin.test.invalid";
process.env.KV_REST_API_URL = KV_URL;
process.env.KV_REST_API_TOKEN = "kv-test-token";
process.env.SLP_AUTH_SECRET = "famlogin-test-secret";
process.env.STRIPE_SECRET_KEY = "sk_test_famlogin";

const KV = { K: new Map(), H: new Map(), TTL: new Map(), log: [] };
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
      if (c[1].startsWith("-- homework:report\n")) {
        const [, , , key, childId, expected, next, ttl] = c;
        if (hash(key).get(childId) !== expected) return 0;
        hash(key).set(childId, next);
        KV.TTL.set(key, Number(ttl));
        return 1;
      }
      if (c[1].startsWith("-- famlogin:update\n")) {
        if (KV.K.get(c[3]) !== c[4]) return 0;
        kvExec(c[6] === "0" ? ["SET", c[3], c[5]] : ["SET", c[3], c[5], "EX", c[6]]);
        return 1;
      }
      if (c[1].startsWith("-- slpacct:update\n")) return KV.K.get(c[3]) === c[4] ? kvExec(["SET", c[3], c[5]]) : null;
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
    case "SCAN": return ["0", []];
    case "LRANGE": return [];
    default: throw new Error("fake kv does not speak " + op);
  }
}
const realFetch = globalThis.fetch;
// GoHighLevel, when a test turns it on (Add a family's one email): the
// contact upsert and the message, each kept to be read.
const GHL = [];
let refuseMail = false;
let refuseStoreCommand = () => false;
globalThis.fetch = async (url, init) => {
  const u = String(url);
  if (u.startsWith("https://services.leadconnectorhq.com/")) {
    const body = JSON.parse(init.body);
    GHL.push({ path: u.slice("https://services.leadconnectorhq.com".length), body });
    if (refuseMail && u.endsWith("/conversations/messages")) return Response.json({ error: "message refused" }, { status: 422 });
    return Response.json(u.endsWith("/contacts/upsert") ? { contact: { id: "ghl-contact-1" } } : { messageId: "ghl-message-1" });
  }
  if (u === KV_URL) {
    const cmd = JSON.parse(init.body);
    KV.log.push(cmd.map(String));
    if (refuseStoreCommand(cmd)) return new Response("{}", { status: 503 });
    return Response.json({ result: kvExec(cmd) });
  }
  if (/^http:\/\/127\.0\.0\.1:/.test(u)) return realFetch(url, init);
  return new Response("{}", { status: 404 });
};
// Stripe never has a plan for anyone here: coverage comes from the account
// stamps alone (no `terms` is grandfathered, and covered).
const stripe = { subscriptions: { search: async () => ({ data: [], has_more: false }), list: async () => ({ data: [] }), retrieve: async () => { throw new Error("none"); } }, customers: { list: async () => ({ data: [] }) } };
function FakeStripe() { return stripe; }

const cache = new Map();
function loadTs(file) {
  if (cache.has(file)) return cache.get(file).exports;
  const mod = { exports: {} }; cache.set(file, mod);
  const js = ts.transpileModule(readFileSync(file, "utf8"), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true } }).outputText;
  const req = (s) => s === "stripe" ? FakeStripe
    : s.startsWith("@/") ? loadTs(path.join(APP, s.slice(2) + (s.endsWith(".ts") ? "" : ".ts")))
    : s === "next/server" ? require(path.join(APP, "node_modules/next/server"))
    : require(s);
  new Function("require", "module", "exports", js)(req, mod, mod.exports);
  return mod.exports;
}
const L = (rel) => loadTs(path.join(APP, rel));

const ERRS = [];
const realErr = console.error;
console.error = (...a) => { ERRS.push(a.map(String).join(" ")); };

let A, F, SU, C, R = {};
try {
  A = L("lib/slpAuth.ts"); F = L("lib/familyLogin.ts"); SU = L("lib/signups.ts"); C = L("lib/caseload.ts");
  for (const [k, rel] of Object.entries({
    login: "app/api/family/login/route.ts", password: "app/api/family/password/route.ts", slpLogin: "app/api/slp/login/route.ts",
    invite: "app/api/slp/invite/route.ts", claim: "app/api/slp/claim/route.ts", child: "app/api/slp/child/route.ts", roster: "app/api/slp/route.ts",
    family: "app/api/slp/family/route.ts", homework: "app/api/homework/route.ts", childgames: "app/api/slp/childgames/route.ts",
    signIn: "app/api/slp/auth/request/route.ts",
    verify: "app/api/slp/auth/verify/route.ts", code: "app/api/slp/auth/code/route.ts",
  })) R[k] = L(rel);
} catch (e) {
  console.log("(could not load the modules: " + (e && e.stack) + ")");
}
ok("the login library, the sign-up rule and every route load", !!(A && F && SU && R.login && R.password && R.slpLogin && R.invite && R.claim && R.child && R.roster && R.family));

let ip = 0;
const cookieFor = (email) => "slp_session=" + encodeURIComponent(A.signSession({ email, code: "", iat: Date.now(), exp: Date.now() + 600000 }));
async function call(route, method, url, o = {}) {
  ip++;
  const requestUrl = new URL(url, "https://sona.test.invalid");
  const h = new Headers({ "content-type": "application/json", "x-real-ip": "10.7." + ((ip >> 8) & 255) + "." + (ip & 255), origin: o.origin || requestUrl.origin });
  if (o.as) h.set("cookie", cookieFor(o.as));
  const init = { method, headers: h };
  if (o.body !== undefined) init.body = JSON.stringify(o.body);
  const res = await route[method](new NextRequest(requestUrl, init));
  let json = null; try { json = await res.clone().json(); } catch { json = null; }
  return { status: res.status, json, location: res.headers.get("location"), session: res.headers.has("set-cookie") };
}
const iso = () => new Date().toISOString();
function seedAcct(email, code, o = {}) {
  const a = { email, name: o.name || "Rachel K", clinic: o.clinic || "", code, familyKey: "ABCD2345", createdAt: iso() };
  if (o.terms) a.terms = o.terms;
  KV.K.set("slpacct:" + email, JSON.stringify(a));
  KV.K.set("slpcode:" + code, email);
}
const allStored = () => [...KV.K.values(), ...[...KV.H.values()].flatMap((m) => [...m.entries()].flat())].map(String);

if (A && F && SU && R.login) {
  const RACHEL = "rachel@brightsteps.org", SAM = "sam@riverside-schools.org";
  seedAcct(RACHEL, "rachel-k4", { clinic: "Bright Steps" });                  // no terms: grandfathered, covered
  seedAcct(SAM, "sam-p2", { name: "Sam P", terms: C.CASELOAD_TERMS });        // the dashboard is open, the caseload is not covered

  // A clinician's own login is valid before setting up a caseload, and
  // remains completely separate after they invite their first family.
  {
    const email = "personal@example.org", user = "slpotter2784", password = "yhx26zw3";
    const code = "sp01234567890123456789", childId = "ownphone1";
    const acct = { email, createdAt: iso(), code: "", name: "", clinic: "" };
    const login = { v:1, personal:true, owner:email, code, user, cid:"", inv:"", own:false,
      ...F.hashPassword(password), createdAt:iso(), changedAt:"", usedAt:"" };
    const me = L("app/api/slp/auth/me/route.ts");
    const covered = L("app/api/slp/covered/route.ts");
    const accountKey = "slpacct:" + email;
    KV.K.set(accountKey, JSON.stringify(acct));
    const status = () => call(me, "GET", "/api/slp/auth/me", { as:email });
    ok("the initial verified dashboard requests a personal login even before profile setup", (await status()).json?.appLogin === null);
    KV.K.set(F.loginKey(user), JSON.stringify(login));
    KV.K.set("slppersonal:" + email, user);
    KV.K.set("slppersonalcode:" + code, user);
    const after = await status();
    ok("next visit receives the username without a password", after.json.appLogin === user && !JSON.stringify(after.json).includes(password));
    const phone = (pw) => call(R.login, "POST", "/api/family/login", { body:{username:user,password:pw,childId} });
    const coverage = ticket => call(covered, "POST", "/api/slp/covered", { body:{code:code.toUpperCase(),ticket} });
    const start = KV.log.length;
    const result = await phone(password);
    ok("verified clinician with no caseload can use the iPhone login", result.status===200 && result.json?.valid===true &&
      result.json.user===user && result.json.code===code.toUpperCase() && result.json.inv==="" && !!result.json.ticket);
    if (result.json?.ticket) {
      const ticket = result.json.ticket;
      const decoded = A.readTicket(ticket, code, {allowPersonal:true});
      ok("personal ticket is limited to coverage on that device", decoded?.personal===1 && decoded.self===1 && decoded.cid===childId &&
        !A.readTicket(ticket,code) && !A.verifyTicket(ticket,code));
      ok("personal access covers the app without a family or practice sharing", (await coverage(ticket)).json?.covered===true);
      ok("signing in counts no family, creates no invite and looks up no patient",
        !KV.log.slice(start).some(cmd => /^(slp:|slpcode:|slpinv:|slpredeem:|slphw:|famlogins:)/.test(String(cmd[1]))));
      const report = await call(L("app/api/pilot/route.ts"),"POST","/api/pilot",{body:{code,slp:code,childId,ticket,consent:true}});
      ok("even a client choosing to share cannot add the therapist to a caseload",
        report.status===403 && /No thanks/.test(report.json?.error) && !KV.H.get("slp:"+code)?.size);
      const renewal = await coverage(A.signTicket(code,-1,childId,{self:true,personal:true}));
      const refreshed = A.readTicket(renewal.json.ticket,code,{allowPersonal:true});
      ok("renewal preserves personal scope with no roster access", refreshed?.personal===1 && refreshed.cid===childId &&
        !A.readTicket(renewal.json.ticket,code) && (await coverage(renewal.json.ticket)).json.covered===true);
      const next = "Maple Forest 4";
      const changed = await call(R.password, "POST", "/api/family/password", {body:{username:user,password,newPassword:next}});
      ok("personal credentials support in-app password changes", changed.json.ok && !(await phone(password)).json.valid && (await phone(next)).json.valid);
      KV.K.delete(accountKey);
      ok("a removed clinician loses both sign-in and coverage", !(await phone(next)).json.valid && (await coverage(ticket)).json.covered===false);
    }
    for (const key of [accountKey,F.loginKey(user),F.failKey(user),"slppersonal:"+email,"slppersonalcode:"+code]) KV.K.delete(key);
  }

  // ── the credentials themselves ──
  const users = Array.from({ length: 300 }, () => F.makeUsername());
  ok("a username is a friendly word and four digits", users.every((u) => /^[a-z]+\d{4}$/.test(u) && F.LOGIN_WORDS.includes(u.replace(/\d+$/, ""))), users.slice(0, 4).join(" "));
  ok("…from words that are not common first names", !F.LOGIN_WORDS.some((w) => /^(daisy|iris|jade|robin|ruby|lily|rose|max|leo|river|willow|maple|sky)$/.test(w)), F.LOGIN_WORDS.join());
  const pws = Array.from({ length: 300 }, () => F.makePassword());
  ok("a made password is 8 characters of the family key's unambiguous alphabet, in lower case (no shift key on a phone)",
    F.PASS_ALPHABET === "abcdefghjkmnpqrstuvwxyz23456789" && pws.every((p) => p.length === 8 && [...p].every((ch) => F.PASS_ALPHABET.includes(ch))), pws.slice(0, 3).join(" "));
  ok("…and they do not repeat", new Set(pws).size === pws.length);
  const h = F.hashPassword("k7mpqx2a");
  ok("only a salted scrypt hash is kept", /scryptSync/.test(read("lib/familyLogin.ts")) && h.salt.length >= 16 && h.hash.length >= 32 && h.hash !== F.hashPassword("k7mpqx2a").hash);
  ok("a made password forgives case and spaces as a parent retypes it; one the family chose is exact",
    F.checkPassword("K7MP QX2A", { ...h, own: false }) && F.checkPassword("k7mp-qx2a", { ...h, own: false }) &&
    F.checkPassword("k7mpqx2a", { ...h, own: true }) && !F.checkPassword("K7MPQX2A", { ...h, own: true }) && !F.checkPassword("", { ...h, own: false }));

  // ── the clinician makes a login for a child they added ──
  let r = await call(R.invite, "POST", "/api/slp/invite", { as: RACHEL, body: { label: "MK", sounds: ["S"], pos: "i", repsPerDay: 20 } });
  const tok = r.json && r.json.invite && r.json.invite.token;
  ok("(a child is added: an invite)", r.status === 200 && !!tok, r);
  const otherInvite = (await call(R.invite, "POST", "/api/slp/invite", { as: RACHEL, body: { label: "AB" } })).json.invite;
  const createForSameClient = () => F.makeLogin("rachel-k4", RACHEL, { inv: otherInvite.token });
  const concurrent = (await Promise.all([createForSameClient(), createForSameClient()])).filter(Boolean);
  ok("two simultaneous login requests for one waiting client leave one manageable login",
    concurrent.length === 1 && concurrent[0].user === hash("famlogins:rachel-k4").get("inv:" + otherInvite.token) &&
    [...KV.K.entries()].filter(([k, v]) => k.startsWith("famlogin:") && JSON.parse(v).inv === otherInvite.token).length === 1);
  const oldLogin = await F.readLogin(concurrent[0].user);
  const resetLogin = await createForSameClient();
  ok("a delayed family password change cannot undo a newer password reset",
    !await F.setOwnPassword(oldLogin, "Other family password") && !!(await F.verifyLogin(resetLogin.user, resetLogin.password)).rec);
  await call(R.invite, "DELETE", "/api/slp/invite", { as: RACHEL, body: { token: otherInvite.token } });
  r = await call(R.slpLogin, "POST", "/api/slp/login", { body: { inv: tok } });
  ok("making a login needs the clinician signed in", r.status === 401, r);
  r = await call(R.slpLogin, "POST", "/api/slp/login", { as: SAM, body: { inv: tok } });
  ok("…and the clinic code comes from the session: another clinician cannot make a login for this invite", r.status === 404, r);
  r = await call(R.slpLogin, "POST", "/api/slp/login", { as: RACHEL, body: { inv: "ABCDEFGHJK99" } });
  ok("…nor for an invite that does not exist", r.status === 404, r);
  r = await call(R.slpLogin, "POST", "/api/slp/login", { as: RACHEL, body: { inv: tok } });
  const made = r.json || {};
  ok("the clinician gets a username and a password, once", r.status === 200 && /^[a-z]+\d{4}$/.test(made.user) && /^[a-z2-9]{8}$/.test(made.password) && made.reset === false, r);
  const rec0 = JSON.parse(KV.K.get("famlogin:" + made.user) || "null");
  ok("the login holds who and what it is for, and nothing about a child",
    !!rec0 && JSON.stringify(Object.keys(rec0).sort()) === JSON.stringify(["changedAt", "cid", "code", "createdAt", "hash", "inv", "own", "owner", "salt", "usedAt", "user", "v"]) &&
    rec0.code === "rachel-k4" && rec0.owner === RACHEL && rec0.inv === tok && rec0.cid === "" && rec0.own === false, rec0);
  ok("the password itself is stored nowhere", !allStored().some((v) => v.includes(made.password)));
  ok("an unused login lives no longer than its invite (30 days)", KV.TTL.get("famlogin:" + made.user) <= 30 * 86400 && KV.TTL.get("famlogin:" + made.user) > 29 * 86400, KV.TTL.get("famlogin:" + made.user));
  ok("the clinician's index ties it to the invite", KV.H.get("famlogins:rachel-k4")?.get("inv:" + tok) === made.user);
  r = await call(R.roster, "GET", "/api/slp", { as: RACHEL });
  const inv0 = (r.json && r.json.invites || []).find((i) => i.token === tok);
  ok("the dashboard lists the login's username with its invite, and never a password, salt or hash",
    !!inv0 && inv0.login && inv0.login.user === made.user && inv0.login.own === false && !/"(password|salt|hash)"/.test(JSON.stringify(r.json)), inv0);

  // ── the family logs in ──
  const before = { code: KV.K.get("slpredeem:rachel-k4"), owner: KV.K.get("slpredeem-owner:" + RACHEL) };
  r = await call(R.login, "POST", "/api/family/login", { body: { username: made.user, password: "wrongpass", childId: "phoneA1" } });
  ok("a wrong password is a plain no", r.status === 200 && r.json.ok === true && r.json.valid === false && !r.json.ticket, r);
  r = await call(R.login, "POST", "/api/family/login", { body: { username: "nobody1234", password: made.password, childId: "phoneA1" } });
  ok("…and an unknown username is the same no", r.status === 200 && r.json.ok === true && r.json.valid === false && Object.keys(r.json).length === 2, r);
  ok("(wrong tries do not count as sign-ups)", KV.K.get("slpredeem:rachel-k4") === before.code);
  r = await call(R.login, "POST", "/api/family/login", { body: { username: " " + made.user.toUpperCase() + " ", password: made.password.toUpperCase().slice(0, 4) + " " + made.password.toUpperCase().slice(4), childId: "phoneA1" } });
  const won = r.json || {};
  ok("the right username and password, typed loosely, connect the family", r.status === 200 && won.valid === true && won.user === made.user && won.code === "RACHEL-K4" && won.name === "Bright Steps", r);
  const tk = A.readTicket(won.ticket, "rachel-k4");
  ok("…with an enrolment ticket for the clinician's code, bound to THIS device's own child id", !!tk && tk.t === "enrol" && tk.cid === "phoneA1", tk);
  ok("…and the invite token, so a yes can claim the clinician's first target", won.inv === tok, won);
  ok("a login counts as a sign-up, on the same two counters as the link",
    KV.K.get("slpredeem:rachel-k4") === String(Number(before.code || 0) + 1) && KV.K.get("slpredeem-owner:" + RACHEL) === String(Number(before.owner || 0) + 1) && KV.TTL.get("slpredeem:rachel-k4") === 400 * 86400, [KV.K.get("slpredeem:rachel-k4"), KV.K.get("slpredeem-owner:" + RACHEL)]);
  const rec1 = JSON.parse(KV.K.get("famlogin:" + made.user));
  ok("a used login lives 400 days from its last use", !!rec1.usedAt && KV.TTL.get("famlogin:" + made.user) === F.LOGIN_TTL && F.LOGIN_TTL === 400 * 86400);

  // ── the walls ──
  for (let i = 0; i < 10; i++) await call(R.login, "POST", "/api/family/login", { body: { username: made.user, password: "nope" + i, childId: "x" } });
  r = await call(R.login, "POST", "/api/family/login", { body: { username: made.user, password: made.password, childId: "x" } });
  ok("ten wrong passwords in an hour lock the username for the hour, even against the right one", r.status === 429 && r.json.valid === false && /Too many tries/.test(r.json.error) && KV.TTL.get("famloginfail:" + made.user) === 3600, r);
  KV.K.delete("famloginfail:" + made.user);
  // All verified clinicians can add families past the old fallback limit.
  KV.K.set("slpredeem:rachel-k4", "100000");
  r = await call(R.login, "POST", "/api/family/login", { body: { username: made.user, password: made.password, childId: "phoneA1" } });
  ok("a covered clinician's families are never capped", r.status === 200 && r.json.valid === true, r);
  KV.K.set("slpredeem:rachel-k4", "1"); KV.K.set("slpredeem-owner:" + RACHEL, "1");
  r = await call(R.invite, "POST", "/api/slp/invite", { as: SAM, body: { label: "JT", sounds: ["R"], pos: "mix", repsPerDay: 20 } });
  const samTok = r.json.invite.token;
  r = await call(R.slpLogin, "POST", "/api/slp/login", { as: SAM, body: { inv: samTok } });
  const samMade = r.json;
  KV.K.set("slpredeem:sam-p2", "60");
  r = await call(R.login, "POST", "/api/family/login", { body: { username: samMade.user, password: samMade.password, childId: "phoneS1" } });
  ok("an unpaid clinician's 61st signup succeeds and is counted",
    r.status === 200 && r.json.valid && !!r.json.ticket && KV.K.get("slpredeem:sam-p2") === "61", r);
  KV.K.set("slpredeem:sam-p2", "0"); KV.K.delete("slpredeem-owner:" + SAM);
  KV.K.set("slpcode:sam-p2", "someone-else@riverside-schools.org");
  r = await call(R.login, "POST", "/api/family/login", { body: { username: samMade.user, password: samMade.password, childId: "phoneS1" } });
  ok("a login whose clinician no longer holds the code connects nobody", r.status === 200 && r.json.valid === false, r);
  KV.K.set("slpcode:sam-p2", SAM);
  // the redeem route keeps its own copy of the rule: the two must agree
  const redeem = readFileSync(path.join(APP, "app/api/slp/redeem/route.ts"), "latin1");
  ok("the link and the login count against the same cap: the same 60, the same two counters, the same 400 days",
    SU.REDEEM_CAP === Number((redeem.match(/const REDEEM_CAP = (\d+);/) || [])[1]) && SU.SIGNUP_WINDOW_S === 400 * 86400 &&
    /"slpredeem:" \+ code/.test(redeem) && /"slpredeem-owner:"/.test(redeem) && /60 \* 60 \* 24 \* 400/.test(redeem) &&
    /"slpredeem:"/.test(read("lib/signups.ts")) && /"slpredeem-owner:"/.test(read("lib/signups.ts")) && /isCovered \? Infinity : REDEEM_CAP/.test(read("lib/signups.ts")));

  // ── the family says yes: the login becomes the child's ──
  r = await call(R.claim, "POST", "/api/slp/claim", { body: { code: "rachel-k4", ticket: won.ticket, childId: "phoneA1", inv: tok } });
  ok("(a yes claims the invite with the login's ticket)", r.status === 200 && r.json.claimed === true, r);
  const rec2 = JSON.parse(KV.K.get("famlogin:" + made.user));
  ok("the claim moves the login to the child: off the invite, onto the child, 400 days",
    rec2.inv === "" && rec2.cid === "phoneA1" && KV.H.get("famlogins:rachel-k4").get("cid:phoneA1") === made.user && !KV.H.get("famlogins:rachel-k4").has("inv:" + tok) && KV.TTL.get("famlogin:" + made.user) === F.LOGIN_TTL, rec2);
  r = await call(R.login, "POST", "/api/family/login", { body: { username: made.user, password: made.password, childId: "phoneB2" } });
  const tkB = A.readTicket(r.json.ticket, "rachel-k4");
  ok("the same login on a second phone connects it as its own device: its own child id, no invite to claim",
    r.json.valid === true && r.json.inv === "" && tkB && tkB.cid === "phoneB2", r.json);
  r = await call(R.roster, "GET", "/api/slp", { as: RACHEL });
  const kidA = (r.json.kids || []).find((k) => k.childId === "phoneA1");
  ok("the dashboard shows the login on the child it became", kidA && kidA.login && kidA.login.user === made.user && kidA.login.own === false, kidA);

  // ── the family makes the password their own ──
  r = await call(R.password, "POST", "/api/family/password", { body: { username: made.user, password: "wrongpass", newPassword: "our own words" } });
  ok("changing the password needs the current one", r.status === 403 && /current password/.test(r.json.error), r);
  r = await call(R.password, "POST", "/api/family/password", { body: { username: made.user, password: made.password, newPassword: "short" } });
  ok("…and a new one of at least 8 characters", r.status === 400 && /at least 8/.test(r.json.error), r);
  r = await call(R.password, "POST", "/api/family/password", { body: { username: made.user, password: made.password, newPassword: made.user } });
  ok("…that is not the username", r.status === 400, r);
  r = await call(R.password, "POST", "/api/family/password", { body: { username: made.user, password: made.password, newPassword: "Our Own Words 7" } });
  ok("the family changes it", r.status === 200 && r.json.ok === true, r);
  ok("…and now only they know it: the clinician's password no longer works, theirs does, exactly as typed",
    (await call(R.login, "POST", "/api/family/login", { body: { username: made.user, password: made.password, childId: "c" } })).json.valid === false &&
    (await call(R.login, "POST", "/api/family/login", { body: { username: made.user, password: "Our Own Words 7", childId: "c" } })).json.valid === true &&
    (await call(R.login, "POST", "/api/family/login", { body: { username: made.user, password: "our own words 7", childId: "c" } })).json.valid === false);
  ok("the new password is stored nowhere either", !allStored().some((v) => v.includes("Our Own Words 7")));
  r = await call(R.roster, "GET", "/api/slp", { as: RACHEL });
  ok("the dashboard says the family chose their own", (r.json.kids || []).find((k) => k.childId === "phoneA1").login.own === true);

  // ── a forgotten password: the clinician makes a new one ──
  r = await call(R.slpLogin, "POST", "/api/slp/login", { as: RACHEL, body: { childId: "phoneA1" } });
  ok("New password keeps the username and gives a fresh password the clinician knows again",
    r.status === 200 && r.json.user === made.user && r.json.reset === true && r.json.password !== made.password &&
    (await call(R.login, "POST", "/api/family/login", { body: { username: made.user, password: r.json.password, childId: "c" } })).json.valid === true &&
    (await call(R.login, "POST", "/api/family/login", { body: { username: made.user, password: "Our Own Words 7", childId: "c" } })).json.valid === false &&
    JSON.parse(KV.K.get("famlogin:" + made.user)).own === false, r);
  // a child who joined by link has no login, and gets none here (a second phone would be a second child)
  hash("slpmeta:rachel-k4").set("linkkid9", JSON.stringify({ joinedAt: iso() }));
  r = await call(R.slpLogin, "POST", "/api/slp/login", { as: RACHEL, body: { childId: "linkkid9" } });
  ok("a child who joined by link gets no new login from the child page", r.status === 400 && /Logins are made when you add a child/.test(r.json.error), r);

  // ── deletions take the login with them ──
  r = await call(R.child, "DELETE", "/api/slp/child", { as: RACHEL, body: { childId: "phoneA1" } });
  ok("removing the child deletes their login", r.status === 200 && !KV.K.has("famlogin:" + made.user) && !KV.H.get("famlogins:rachel-k4").has("cid:phoneA1"), r);
  r = await call(R.login, "POST", "/api/family/login", { body: { username: made.user, password: "anything8", childId: "c" } });
  ok("…so it no longer connects anyone", r.json.valid === false);
  r = await call(R.invite, "POST", "/api/slp/invite", { as: RACHEL, body: { label: "BB", sounds: [], repsPerDay: 20 } });
  const tok2 = r.json.invite.token;
  const made2 = (await call(R.slpLogin, "POST", "/api/slp/login", { as: RACHEL, body: { inv: tok2 } })).json;
  r = await call(R.invite, "DELETE", "/api/slp/invite", { as: RACHEL, body: { token: tok2 } });
  ok("cancelling an invite deletes the login made for it", r.status === 200 && !KV.K.has("famlogin:" + made2.user) && !KV.H.get("famlogins:rachel-k4").has("inv:" + tok2), r);
  const made3 = (await call(R.slpLogin, "POST", "/api/slp/login", { as: SAM, body: { inv: samTok } })).json;
  r = await call(R.slpLogin, "DELETE", "/api/slp/login", { as: SAM, body: { inv: samTok } });
  ok("Delete login deletes it (and works whatever the clinician pays)", r.status === 200 && !KV.K.has("famlogin:" + made3.user), r);
  r = await call(R.slpLogin, "DELETE", "/api/slp/login", { as: SAM, body: { inv: samTok } });
  ok("…once", r.status === 404, r);

  // ── a slow step in between never writes an old copy back ──
  const bigTries = KV.K.get("famloginfail:" + samMade.user);
  ok("a huge password is turned away before the slow hash, and is not a try",
    (await call(R.login, "POST", "/api/family/login", { body: { username: samMade.user, password: "x".repeat(5000), childId: "c" } })).json.valid === false &&
    KV.K.get("famloginfail:" + samMade.user) === bigTries && /pw\.length > 4 \* OWN_MAX/.test(read("lib/familyLogin.ts")));
  r = await call(R.invite, "POST", "/api/slp/invite", { as: RACHEL, body: { label: "CD", sounds: ["L"], repsPerDay: 20 } });
  const tok4 = r.json.invite.token;
  const made4 = (await call(R.slpLogin, "POST", "/api/slp/login", { as: RACHEL, body: { inv: tok4 } })).json;
  const stale = await F.readLogin(made4.user);
  await F.moveLoginToChild("rachel-k4", tok4, "phoneC3");   // the family's yes lands while a login waits on the cap's check
  await F.markUsed(stale);
  const rec4 = JSON.parse(KV.K.get("famlogin:" + made4.user));
  ok("marking a login used after a claim keeps the claim: it stays the child's", rec4.cid === "phoneC3" && rec4.inv === "" && !!rec4.usedAt, rec4);
  await F.deleteLogin("rachel-k4", { cid: "phoneC3" });
  ok("…and a login deleted in between stays deleted, used or given a new password",
    (await F.markUsed(stale), !KV.K.has("famlogin:" + made4.user)) &&
    (await F.setOwnPassword(stale, "a brand new one")) === false && !KV.K.has("famlogin:" + made4.user));

  // ── ADD A FAMILY (SLPCLEAN1, Travis, 17 Nov 2026: "automatically create a
  //    custom login username password for a parent with their email ...
  //    super easily share"): one step makes the invite, its login and ONE
  //    email to the parent, through GoHighLevel, tagged as the parent invite ──
  {
    const PAT = "pat@newclinic.org";
    seedAcct(PAT, "pat-n1", { name: "Pat N", terms: C.PRO_TERMS });
    process.env.GHL_API_TOKEN = "ghl-test-token"; process.env.GHL_LOCATION_ID = "loc-test";
    const famBody = { parentEmail: "  parent@example.com ", label: "JT", age: "6", sounds: ["r", "S"], child: "Mia", note: "private note", pos: "v", repsPerDay: 90 };
    r = await call(R.family, "POST", "/api/slp/family", { body: famBody });
    ok("Add a family needs the clinician signed in", r.status === 401, r);
    r = await call(R.family, "POST", "/api/slp/family", { as: RACHEL, body: famBody, origin: "https://elsewhere.example" });
    ok("…from the dashboard's own site", r.status === 403, r);
    r = await call(R.family, "POST", "/api/slp/family", { as: PAT, body: { label: "JT" } });
    ok("a Pro-era clinician adds a covered family without buying a plan", r.status === 200 && r.json.covered && r.json.password, r);
    const FRAN = "fran@freedash.org";
    seedAcct(FRAN, "fran-f1", { name: "Fran", terms: C.FREE_DASHBOARD_TERMS });
    KV.K.set("slpacct:" + FRAN, JSON.stringify({ ...JSON.parse(KV.K.get("slpacct:" + FRAN)), freeDashboard: true }));
    r = await call(R.family, "POST", "/api/slp/family", { as: FRAN, body: { label: "JT" } });
    ok("a previous free dashboard also adds covered families", r.status === 200 && r.json.covered && r.json.password, r);
    r = await call(R.family, "POST", "/api/slp/family", { as: RACHEL, body: { label: "JT" } });
    ok("without email the clinician gets a working login to share directly, with no send or daily email charge",
      r.status === 200 && !!r.json.password && !r.json.emailError && r.json.emailed === false && GHL.length === 0 &&
      KV.K.has("famlogin:" + r.json.user) && !KV.K.has("slpinvmail:" + RACHEL + ":" + new Date().toISOString().slice(0, 10)));
    r = await call(R.family, "POST", "/api/slp/family", { as: RACHEL, body: { parentEmail: "not an email" } });
    ok("…a wrong-looking one, no family", r.status === 400 && /doesn't look right/.test(r.json.error), r);
    ok("no parent email was sent or persisted during validation or direct sharing", GHL.length === 0 && !KV.log.some((c) => c.join(" ").includes("parent@example.com")));
    for (const [stage, rejects] of [
      ["invite data", ([op, key]) => op === "SET" && key.startsWith("inv:rachel-k4:")],
      ["invite index", ([op, key]) => op === "HSET" && key === "inv:rachel-k4"],
      ["login index", ([op, key]) => /^HSET/.test(op) && key === "famlogins:rachel-k4"],
    ]) {
      const before = [...KV.K.keys()].filter((k) => k.startsWith("inv:rachel-k4:") || k.startsWith("famlogin:")).sort();
      const indexesBefore = ["inv:rachel-k4", "famlogins:rachel-k4"].map((k) => [...hash(k).keys()].sort());
      refuseStoreCommand = rejects;
      r = await call(R.family, "POST", "/api/slp/family", { as: RACHEL, body: famBody });
      refuseStoreCommand = () => false;
      const after = [...KV.K.keys()].filter((k) => k.startsWith("inv:rachel-k4:") || k.startsWith("famlogin:")).sort();
      const indexesAfter = ["inv:rachel-k4", "famlogins:rachel-k4"].map((k) => [...hash(k).keys()].sort());
      ok("a refused " + stage + " write returns retry, emails nobody and leaves no partial family",
        r.status === 503 && !r.json.password && !GHL.length && JSON.stringify(after) === JSON.stringify(before) &&
        JSON.stringify(indexesBefore) === JSON.stringify(indexesAfter));
      GHL.length = 0;
    }
    refuseStoreCommand = ([op, key]) => op === "SET" && key.startsWith("slptok:");
    r = await call(R.signIn, "POST", "/api/slp/auth/request", { body: { email: "test-signin@clinic.example" } });
    refuseStoreCommand = () => false;
    ok("a sign-in link is emailed only after the store accepts it", r.status === 503 && !r.json.sent && !GHL.length);
    GHL.length = 0;
    for (const prefix of ["inv:rachel-k4:", "famlogin:"]) {
      const before = ["inv:rachel-k4", "famlogins:rachel-k4"].map((k) => [...hash(k).entries()]);
      refuseStoreCommand = ([op, key]) => op === "MGET" && key.startsWith(prefix);
      const unavailable = await call(R.roster, "GET", "/api/slp", { as: RACHEL });
      refuseStoreCommand = () => false;
      const after = ["inv:rachel-k4", "famlogins:rachel-k4"].map((k) => [...hash(k).entries()]);
      ok("a caseload read outage preserves pending " + (prefix === "famlogin:" ? "logins" : "invites") + " for the next visit",
        unavailable.status === 503 && JSON.stringify(before) === JSON.stringify(after));
    }
    const firstClinician = "verified.new@clinic.example";
    const signup = await call(R.signIn, "POST", "/api/slp/auth/request", { body: { email: firstClinician, wantCode: true, flow: "trial" } });
    const welcome = GHL.find((g) => g.path === "/conversations/messages")?.body;
    const verifyUrl = welcome.message.match(/https:\/\/sona\.test\.invalid(\/api\/slp\/auth\/verify\?token=[\w-]+)/)[1];
    const signInCode = welcome.subject.match(/(\d{3}) (\d{3})/).slice(1).join("");
    ok("the emailed clinician link and code arrive before account creation", signup.json.sent && !signup.session &&
      !KV.K.has("slpacct:" + firstClinician) && welcome.emailTo === firstClinician && !!signInCode);
    const scanned = await call(R.verify, "GET", verifyUrl);
    ok("an email scanner can open the clinician link without spending it or creating an account",
      scanned.status === 200 && !scanned.session && !KV.K.has("slpacct:" + firstClinician));
    const joined = await call(R.verify, "POST", verifyUrl);
    const created = KV.K.get("slpacct:" + firstClinician);
    const replay = await call(R.verify, "POST", verifyUrl);
    const spentCode = await call(R.code, "POST", "/api/slp/auth/code", { body: { email: firstClinician, code: signInCode } });
    ok("confirming the captured link creates one free dashboard without a trial",
      joined.session && joined.location?.endsWith("/slp.html") && JSON.parse(created).terms === C.FREE_THERAPIST_TERMS &&
      !replay.session && !spentCode.session && KV.K.get("slpacct:" + firstClinician) === created);
    GHL.length = 0;
    await call(R.signIn, "POST", "/api/slp/auth/request", { body: { email: RACHEL, wantCode: true } });
    const returning = GHL.find((g) => g.path === "/conversations/messages")?.body;
    const retCode = returning.subject.match(/(\d{3}) (\d{3})/).slice(1).join("");
    const loggedIn = await call(R.code, "POST", "/api/slp/auth/code", { body: { email: RACHEL, code: retCode } });
    const retained = JSON.parse(KV.K.get("slpacct:" + RACHEL));
    ok("the captured code returns an existing clinician to their own caseload with the original terms and family key",
      loggedIn.session && retained.code === "rachel-k4" && retained.familyKey === "ABCD2345" && !("terms" in retained));
    GHL.length = 0;
    refuseMail = true;
    const refusedMail = await call(R.family, "POST", "/api/slp/family", { as: RACHEL, body: { label: "TT", sounds: ["S"], parentEmail: "retry@example.com" } });
    refuseMail = false;
    const manualLogin = await call(R.login, "POST", "/api/family/login", { body: { username: refusedMail.json.user, password: refusedMail.json.password, childId: "manual-device" } });
    ok("if the email provider refuses the message, the dashboard gives the working original credentials for manual sharing",
      refusedMail.status === 200 && !refusedMail.json.emailed && !!refusedMail.json.emailError && manualLogin.json.valid &&
      manualLogin.json.inv === refusedMail.json.invite.token);
    const consent = { code: "rachel-k4", inv: manualLogin.json.inv, ticket: manualLogin.json.ticket, childId: "manual-device" };
    const familyCredentials = { username: refusedMail.json.user, password: refusedMail.json.password };
    const signInAgain = childId => call(R.login, "POST", "/api/family/login", { body: { ...familyCredentials, childId } });
    const loginBeforeClaim = KV.K.get("famlogin:" + familyCredentials.username);
    refuseStoreCommand = ([op, key, field]) => ["HSET", "HSETNX"].includes(op) && key === "famlogins:rachel-k4" && field === "cid:manual-device";
    const interrupted = await call(R.claim, "POST", "/api/slp/claim", { body: consent });
    const stillOffline = await signInAgain("manual-device");
    ok("a fresh login does not report a completed connection while linking the login still fails",
      stillOffline.status === 503 && !stillOffline.json.ticket);
    refuseStoreCommand = () => false;
    const firstAssignment = hash("hw:rachel-k4").get("manual-device");
    const recovered = await signInAgain("manual-device");
    const index = hash("famlogins:rachel-k4");
    ok("a fresh password sign-in finishes the saved consent without needing the previous ticket or invite",
      recovered.json.valid && !recovered.json.inv && index.get("cid:manual-device") === familyCredentials.username &&
      !index.has("inv:" + consent.inv) && hash("hw:rachel-k4").get("manual-device") === firstAssignment);
    // An earlier server could close the invite before even writing the child ID into the login.
    KV.K.set("famlogin:" + familyCredentials.username, loginBeforeClaim);
    index.delete("cid:manual-device");
    index.set("inv:" + consent.inv, familyCredentials.username);
    const secondPhone = await signInAgain("other-device");
    ok("a second phone repairs the completed consent on the original child and receives only its own ticket",
      secondPhone.json.valid && !secondPhone.json.inv && A.readTicket(secondPhone.json.ticket, "rachel-k4")?.cid === "other-device" &&
      index.get("cid:manual-device") === familyCredentials.username && !index.has("inv:" + consent.inv) &&
      !index.has("cid:other-device") && !hash("hw:rachel-k4").has("other-device"));
    const retry = await call(R.claim, "POST", "/api/slp/claim", { body: consent });
    ok("an interrupted consent can finish linking the same child without replacing their assignment",
      interrupted.status === 503 && retry.json.claimed && retry.json.again && !!firstAssignment &&
      hash("hw:rachel-k4").get("manual-device") === firstAssignment &&
      hash("famlogins:rachel-k4").get("cid:manual-device") === refusedMail.json.user &&
      !hash("famlogins:rachel-k4").has("inv:" + consent.inv));
    // The previous write order could instead save the child in the record but
    // fail before making its child index. The matching invite proves consent.
    index.delete("cid:manual-device");
    index.set("inv:" + consent.inv, familyCredentials.username);
    const legacyRepair = await signInAgain("manual-device");
    ok("a saved child login with only its old invite index is reattached to that same child",
      legacyRepair.json.valid && !legacyRepair.json.inv && index.get("cid:manual-device") === familyCredentials.username &&
      !index.has("inv:" + consent.inv) && hash("hw:rachel-k4").get("manual-device") === firstAssignment);
    index.set("inv:" + consent.inv, familyCredentials.username);
    const callsBefore = KV.log.length;
    const ordinary = await signInAgain("manual-device");
    const calls = KV.log.slice(callsBefore);
    await F.loginsFor("rachel-k4");
    ok("a healthy bound login uses its direct child lookup, and the dashboard cleans the old redundant alias",
      ordinary.json.valid && !calls.some(([op, key]) => op === "HGETALL" && key === "famlogins:rachel-k4") &&
      !index.has("inv:" + consent.inv) && index.get("cid:manual-device") === familyCredentials.username);
    const nextFamily = (await call(R.family, "POST", "/api/slp/family", { as: RACHEL, body: { label: "NK", sounds: ["K"] } })).json;
    const otherLogin = childId => call(R.login, "POST", "/api/family/login", { body: { username: nextFamily.user, password: nextFamily.password, childId } });
    const otherClaim = async childId => {
      const login = await otherLogin(childId);
      return call(R.claim, "POST", "/api/slp/claim", { body: { code: "rachel-k4", ticket: login.json.ticket, inv: login.json.inv, childId } });
    };
    const conflict = await otherClaim("manual-device");
    const ownDevice = await otherClaim("different-child");
    ok("a second invitation leaves the first login and plan alone and still works on its intended device",
      conflict.status === 200 && conflict.json.claimed === false && conflict.json.reason === "used" && ownDevice.json.claimed &&
      index.get("cid:manual-device") === familyCredentials.username && index.get("cid:different-child") === nextFamily.user &&
      hash("hw:rachel-k4").get("manual-device") === firstAssignment && JSON.parse(hash("hw:rachel-k4").get("different-child")).hw.sounds.join() === "K");
    index.delete("cid:manual-device");
    index.set("inv:" + consent.inv, familyCredentials.username);
    const removed = await call(R.child, "DELETE", "/api/slp/child", { as: RACHEL, body: { childId: "manual-device" } });
    const orphan = await signInAgain("manual-device");
    ok("a removed child cannot be reconnected by an older, partly linked login",
      removed.json.removed && orphan.json.valid === false && !orphan.json.ticket && !index.has("cid:manual-device"));
    GHL.length = 0;
    r = await call(R.family, "POST", "/api/slp/family", { as: RACHEL, body: famBody });
    const fam = r.json || {};
    ok("one step: a username and a password, once, and the family's link", r.status === 200 && /^[a-z]+\d{4}$/.test(fam.user) && /^[a-z2-9]{8}$/.test(fam.password) && fam.emailed === true &&
      new RegExp("/join\\.html\\?slp=RACHEL-K4&k=ABCD2345&inv=" + (fam.invite && fam.invite.token) + "$").test(fam.link || ""), r);
    ok("the invite keeps the initials, age, sounds, word position and daily goal and excludes the private name and note",
      !!fam.invite && fam.invite.label === "JT" && fam.invite.age === "6" && JSON.stringify(fam.invite.sounds) === '["R","S"]' && fam.invite.pos === "v" && fam.invite.repsPerDay === 90 && fam.invite.note === "" && fam.invite.games === null && !("child" in fam.invite), fam.invite);
    const famRec = JSON.parse(KV.K.get("famlogin:" + fam.user) || "null");
    ok("…the login made for that invite, living no longer than it", !!famRec && famRec.inv === fam.invite.token && famRec.code === "rachel-k4" && KV.H.get("famlogins:rachel-k4")?.get("inv:" + fam.invite.token) === fam.user &&
      KV.TTL.get("famlogin:" + fam.user) <= 30 * 86400 && KV.TTL.get("famlogin:" + fam.user) > 29 * 86400, famRec);
    ok("…the password stored nowhere, only its hash", !allStored().some((v) => v.includes(fam.password)));
    ok("…and the parent's address and the child's name stored nowhere, in no store command", !allStored().some((v) => /parent@example\.com|Mia|private note/.test(v)) && !KV.log.some((c) => /parent@example\.com|Mia/.test(c.join(" "))));
    const upsert = GHL.filter((g) => g.path === "/contacts/upsert"), sentMsg = GHL.filter((g) => g.path === "/conversations/messages");
    ok("ONE email, through GoHighLevel, to the parent, tagged as the parent invite", upsert.length === 1 && sentMsg.length === 1 && upsert[0].body.email === "parent@example.com" &&
      JSON.stringify(upsert[0].body.tags) === '["sona-parent-invite"]' && sentMsg[0].body.emailTo === "parent@example.com", GHL);
    const mail = sentMsg[0] ? sentMsg[0].body : {};
    const both = String(mail.message || "") + "\n" + String(mail.html || "");
    ok("…with the App Store link, Open Sona and tap Log in, the username, the password and the web link",
      both.includes("https://apps.apple.com/us/app/sona-speech/id6785755867") && /Open Sona and tap Log in/.test(mail.message) && mail.message.includes("Username: " + fam.user) &&
      mail.message.includes("Password: " + fam.password) && mail.message.includes(fam.link) && /Rachel K set up Sona for your family/.test(mail.subject), mail.message);
    const freeFamily = "Sona Premium is free for your family through your speech therapist.";
    ok("the email explains how to change the password and promises free Premium",
      /change the password in Sona's Settings, under Your login/.test(mail.message) && mail.message.includes(freeFamily), mail.message);
    ok("…and nothing about the child: no initials, no name, no sound", !/\bJT\b|Mia|\bR\b sound|private note/.test(both), both.slice(0, 400));
    r = await call(R.login, "POST", "/api/family/login", { body: { username: fam.user, password: fam.password, childId: "phoneF1" } });
    ok("the emailed login connects the family, with the invite to claim on their yes", r.status === 200 && r.json.valid === true && r.json.inv === fam.invite.token, r);
    // the daily cap, shared with the invite's email: the login is made, the email is not sent
    GHL.length = 0;
    KV.K.set("slpinvmail:" + SAM + ":" + new Date().toISOString().slice(0, 10), "30");
    r = await call(R.family, "POST", "/api/slp/family", { as: SAM, body: { parentEmail: "other@example.com" } });
    ok("past the 30-a-day parent email cap: the login is still made, and the reply says the email did not go", r.status === 200 && !!r.json.user && r.json.emailed === false && /30 emails today, the daily limit/.test(r.json.emailError) && GHL.length === 0, r);
    ok("…with no initials given, the waiting family is called New family", r.json.invite && r.json.invite.label === "New family", r.json.invite);
    KV.K.delete("slpinvmail:" + SAM + ":" + new Date().toISOString().slice(0, 10));
    // 20 Nov 2026: an older account with a code but no family key met "Finish
    // your profile first". Add a family now mints the key, as Settings would.
    { const a = JSON.parse(KV.K.get("slpacct:" + SAM)); delete a.familyKey; KV.K.set("slpacct:" + SAM, JSON.stringify(a)); }
    r = await call(R.family, "POST", "/api/slp/family", { as: SAM, body: { parentEmail: "nokey@example.com" } });
    const minted = JSON.parse(KV.K.get("slpacct:" + SAM)).familyKey;
    ok("an account with a code but no family key gets one, and the family is added", r.status === 200 && !!r.json.user && typeof minted === "string" && minted.length >= 6 && String(r.json.link || "").includes("k=" + encodeURIComponent(minted)), r);
    r = await call(R.family, "POST", "/api/slp/family", { as: SAM, body: { parentEmail: "third@example.com" } });
    const samMail = GHL.find((g) => g.path === "/conversations/messages");
    ok("an unpaid clinician's email promises the same Premium", r.status === 200 && samMail?.body.message.includes(freeFamily));
    const OWNER = "olivia@brightsteps.example", MEMBER = "zoe@brightsteps.example";
    seedAcct(OWNER, "olivia-k4", { name: "Olivia", terms: C.PRO_TERMS });
    seedAcct(MEMBER, "zoe-k4", { name: "Zoe A", terms: C.PRO_TERMS });
    const clinicMirror = JSON.stringify({ sub: "sub_clinic1", customer: "cus_olivia", status: "active", periodEnd: Math.floor(Date.now() / 1000) + 30 * 86400, cancelAtPeriodEnd: false, checkedAt: Date.now() });
    GHL.length = 0;
    KV.K.set("slpteam-of:" + MEMBER, OWNER);
    hash("slpteam:" + OWNER).set(MEMBER, JSON.stringify({ state: "invited", addedAt: iso() }));
    KV.K.set("slpplan-clinic:" + OWNER, clinicMirror);
    r = await call(R.family, "POST", "/api/slp/family", { as: MEMBER, body: { parentEmail: "fourth@example.com" } });
    ok("a pending team invitation never blocks a family", r.status === 200 && r.json.covered && r.json.emailed);
    GHL.length = 0;
    hash("slpteam:" + OWNER).set(MEMBER, JSON.stringify({ state: "active", addedAt: iso(), acceptedAt: iso() }));
    r = await call(R.family, "POST", "/api/slp/family", { as: MEMBER, body: { parentEmail: "fourth@example.com" } });
    const zoeMail = GHL.find((g) => g.path === "/conversations/messages");
    ok("a joined team member sends the same free message", r.status === 200 && r.json.emailed && zoeMail?.body.message.includes(freeFamily));
    KV.K.set("slpplan-clinic:" + OWNER, JSON.stringify({ ...JSON.parse(clinicMirror), status: "canceled" }));
    r = await call(R.family, "POST", "/api/slp/family", { as: MEMBER, body: { parentEmail: "fifth@example.com" } });
    ok("families remain free after the owner's plan ends", r.status === 200 && r.json.covered && r.json.emailed);
    delete process.env.GHL_API_TOKEN; delete process.env.GHL_LOCATION_ID;
    const famSrc = noComments(read("app/api/slp/family/route.ts"));
    const at = (t) => famSrc.indexOf(t);
    ok("the route keeps every wall, in order, and never logs or takes the clinic code from the body",
      at("liveSession(readSession(req))") > 0 && at("foreignOrigin(req)") > at("liveSession(") && at('key: "slpinvite"') > at("foreignOrigin(") && at('key: "slplogin"') > at('key: "slpinvite"') &&
      at("readAccount(") > at('key: "slplogin"') && at("createInvite(") > at("readAccount(") && at("makeLogin(") > at("createInvite(") && at('bumpDaily("slpinvmail"') > at("makeLogin(") &&
      at("sendFamilyLoginEmail(") > at('bumpDaily("slpinvmail"') && !/console\.(log|error|warn)/.test(famSrc) && !/body\.code|searchParams/.test(famSrc) && !REGISTER.test(famSrc));
  }

  // ── CHILDGAMES1 (Travis, 25 Nov 2026): the therapist sets up the child's
  //    Sona before the login: the sound, where in the word, and which games
  //    the child sees (every game, or a list they pick) ──
  {
    const G = L("lib/childGames.ts");
    ok("a picked list keeps only real games, each once, in the catalog's order; anything else is every game",
      JSON.stringify(G.cleanGames(["HOOPS", "slice", "nope", "hoops"])) === '["slice","hoops"]' && G.cleanGames([]) === null && G.cleanGames("slice") === null &&
      G.cleanGames(["puppy"]) === null && G.cleanGames(undefined) === null);
    process.env.GHL_API_TOKEN = "ghl-test-token"; process.env.GHL_LOCATION_ID = "loc-test";
    r = await call(R.family, "POST", "/api/slp/family", { as: RACHEL, body: { parentEmail: "games@example.com", sounds: ["R"], pos: "f", games: ["hoops", "slice", "nope", "hoops"] } });
    const g = r.json || {};
    ok("Add a family keeps the position and the picked games on the invite", r.status === 200 && g.invite && g.invite.pos === "f" && JSON.stringify(g.invite.games) === '["slice","hoops"]', r);
    delete process.env.GHL_API_TOKEN; delete process.env.GHL_LOCATION_ID;
    r = await call(R.login, "POST", "/api/family/login", { body: { username: g.user, password: g.password, childId: "phoneG1" } });
    const gt = r.json && r.json.ticket;
    r = await call(R.claim, "POST", "/api/slp/claim", { body: { code: "rachel-k4", ticket: gt, childId: "phoneG1", inv: g.invite.token } });
    ok("(the family's yes claims it)", r.status === 200 && r.json.claimed === true, r);
    ok("…and the list is kept for that child, beside homework, never inside it", KV.H.get("hwgames:rachel-k4")?.get("phoneG1") === '["slice","hoops"]' && !String(KV.H.get("hw:rachel-k4")?.get("phoneG1") || "").includes("hoops"));
    r = await call(R.homework, "POST", "/api/homework", { body: { code: "rachel-k4", childId: "phoneG1", ticket: gt } });
    ok("the child's phone reads the games with its homework, and the sound and position are its first homework",
      r.status === 200 && JSON.stringify(r.json.games) === '["slice","hoops"]' && r.json.hw && JSON.stringify(r.json.hw.sounds) === '["R"]' && r.json.hw.pos === "f", r);
    r = await call(R.homework, "POST", "/api/homework", { body: { code: "rachel-k4", childId: "phoneG1", ticket: "forged" } });
    ok("…never without the child's ticket", r.status === 401 && !("games" in (r.json || {})), r);
    // the dashboard's child page
    r = await call(R.childgames, "GET", "/api/slp/childgames?childId=phoneG1", { as: RACHEL });
    ok("the child page can't read a child who is not on the roster yet", r.status === 404, r);
    hash("slp:rachel-k4").set("phoneG1", JSON.stringify({ child: "Ana", age: "6" }));
    r = await call(R.childgames, "GET", "/api/slp/childgames?childId=phoneG1", { as: RACHEL });
    ok("…and reads the list once they are", r.status === 200 && JSON.stringify(r.json.games) === '["slice","hoops"]', r);
    refuseStoreCommand = ([op, key]) => op === "HGET" && key === "hwgames:rachel-k4";
    const failedFamilyRead = await call(R.homework, "POST", "/api/homework", { body: { code: "rachel-k4", childId: "phoneG1", ticket: gt } });
    const failedTherapistRead = await call(R.childgames, "GET", "/api/slp/childgames?childId=phoneG1", { as: RACHEL });
    ok("a game-list read outage asks both family and therapist to retry", failedFamilyRead.status === 503 && failedTherapistRead.status === 503);
    refuseStoreCommand = ([op, key]) => op === "HSET" && key === "hwgames:rachel-k4";
    const failedGameSave = await call(R.childgames, "POST", "/api/slp/childgames", { as: RACHEL, body: { childId: "phoneG1", games: null } });
    ok("a failed change to All games keeps the child's selected list", failedGameSave.status === 503 &&
      hash("hwgames:rachel-k4").get("phoneG1") === '["slice","hoops"]');
    refuseStoreCommand = () => false;
    r = await call(R.childgames, "GET", "/api/slp/childgames?childId=phoneG1");
    ok("…signed in only", r.status === 401, r);
    r = await call(R.childgames, "POST", "/api/slp/childgames", { as: RACHEL, origin: "https://elsewhere.example", body: { childId: "phoneG1", games: ["dino"] } });
    ok("a change comes from the dashboard's own site only", r.status === 403 && KV.H.get("hwgames:rachel-k4").get("phoneG1") === '["slice","hoops"]', r);
    r = await call(R.childgames, "POST", "/api/slp/childgames", { as: SAM, body: { childId: "phoneG1", games: ["dino"] } });
    ok("…and only for a child on that clinician's own roster", r.status === 404, r);
    r = await call(R.childgames, "POST", "/api/slp/childgames", { as: RACHEL, body: { childId: "phoneG1", games: ["dino", "feed"] } });
    ok("the therapist changes the list", r.status === 200 && JSON.stringify(r.json.games) === '["feed","dino"]' && KV.H.get("hwgames:rachel-k4").get("phoneG1") === '["feed","dino"]', r);
    r = await call(R.childgames, "POST", "/api/slp/childgames", { as: RACHEL, body: { childId: "phoneG1", games: null } });
    ok("…or explicitly goes back to every game", r.status === 200 && r.json.games === null && KV.H.get("hwgames:rachel-k4").get("phoneG1") === "null", r);
    r = await call(R.homework, "POST", "/api/homework", { body: { code: "rachel-k4", childId: "phoneG1", ticket: gt } });
    ok("…and the phone hears every game", r.status === 200 && r.json.games === null, r);
    // a closed dashboard may lift a limit, never set one
    const PIA = "pia@closedclinic.org";
    seedAcct(PIA, "pia-c1", { name: "Pia", terms: C.PRO_TERMS });
    hash("slp:pia-c1").set("kid9", JSON.stringify({ child: "Bo" }));
    hash("hwgames:pia-c1").set("kid9", '["slice"]');
    r = await call(R.childgames, "POST", "/api/slp/childgames", { as: PIA, body: { childId: "kid9", games: ["hoops"] } });
    ok("an unpaid dashboard can choose games", r.status === 200 && KV.H.get("hwgames:pia-c1").get("kid9") === '["hoops"]', r);
    r = await call(R.childgames, "POST", "/api/slp/childgames", { as: PIA, body: { childId: "kid9", games: null } });
    ok("…but can always give a child every game back", r.status === 200 && KV.H.get("hwgames:pia-c1").get("kid9") === "null", r);
    const roster = L("lib/roster.ts");
    const invite = await roster.createInvite("rachel-k4", roster.normalizeInvite({label: "AB", sounds: ["TH"], pos: "i"}));
    const savedRow = hash("hw:rachel-k4").get("phoneG1");
    const savedPlan = JSON.parse(savedRow).hw;
    const childProof = { code: "rachel-k4", ticket: gt, childId: "phoneG1" };
    r = await call(R.claim, "POST", "/api/slp/claim", { body: { ...childProof, inv: invite.token } });
    ok("claim returns the saved assignment's sounds and position when the invite proposes a different target",
      r.status === 200 && r.json.ok && r.json.claimed &&
      savedPlan.sounds.join() !== invite.sounds.join() && savedPlan.pos !== invite.pos &&
      r.json.sounds.join() === savedPlan.sounds.join() && r.json.pos === savedPlan.pos &&
      hash("hw:rachel-k4").get("phoneG1") === savedRow, r);
    // Removing the child takes the list with it.
    hash("hwgames:rachel-k4").set("phoneG1", '["slice"]');
    await L("lib/roster.ts").removeChild("rachel-k4", "phoneG1");
    ok("removing the child deletes their game list too", !KV.H.get("hwgames:rachel-k4").has("phoneG1"));
    // Even if an old copy of a record survives deletion, a family that stopped sharing gets no plan and sends no practice.
    hash("hw:rachel-k4").set("phoneG1", savedRow);
    hash("hwgames:rachel-k4").set("phoneG1", '["slice"]');
    const beforeReport = KV.log.length;
    r = await call(R.homework, "POST", "/api/homework", { body: { ...childProof, forId: savedPlan.id, reps: 17 } });
    ok("a removed child receives no assignment or game limits and cannot add progress with the old ticket",
      r.status === 200 && r.json.ok && r.json.hw === null && r.json.games === null &&
      hash("hw:rachel-k4").get("phoneG1") === savedRow &&
      !KV.log.slice(beforeReport).some(cmd => cmd.includes("hw:rachel-k4") || cmd.includes("hwgames:rachel-k4")), r);
    ok("Delete my account deletes every child's game list", /gamesKey\(code\)/.test(noComments(read("lib/slpDelete.ts"))));
  }

  // Follow one real Add a family request through the email, login, consent,
  // assigned practice, the family's report and the clinician's updated view.
  {
    const account = "practice-plan@example.invalid", code = "practice-plan";
    seedAcct(account, code);
    process.env.GHL_API_TOKEN = "local-test";
    process.env.GHL_LOCATION_ID = "local-test";
    const childId = "practice-device";
    const familyHw = L("app/api/homework/route.ts");
    const assign = L("app/api/slp/homework/route.ts");
    const input = { parentEmail: "test-parent@example.invalid", label: "QZ", sounds: ["S"], repsPerDay: 35, interests: ["space", "sports", "space", "private text"] };
    const added = (await call(R.family, "POST", "https://www.speaksona.com/api/slp/family", { as: account, body: input })).json;
    const message = GHL.filter(entry => entry.path === "/conversations/messages").at(-1)?.body.message || "";
    ok("a login created on the old site sends the family to the app in the email and the copied link", added.link.startsWith("https://app.speaksona.com/join.html?") && message.includes(added.link));
    const username = /^Username: (.+)$/m.exec(message)?.[1]?.trim();
    const password = /^Password: (.+)$/m.exec(message)?.[1]?.trim();
    ok("the email carries usable credentials and leaves the client's interests and label out", added.emailed && username === added.user && password === added.password && !/QZ|space|sports|private text/i.test(message));
    const login = (await call(R.login, "POST", "/api/family/login", { body: { username, password, childId } })).json;
    const creds = { code, childId, ticket: login.ticket };
    const get = async extra => call(familyHw, "POST", "/api/homework", { body: { ...creds, ...extra } });
    ok("signing in alone does not claim the plan", login.valid && !(await get()).json.hw && !hash("slpmeta:" + code).has(childId));
    const claimed = await call(R.claim, "POST", "/api/slp/claim", { body: { ...creds, inv: login.inv } });
    const plan = (await get()).json.hw;
    ok("after consent the family receives the clinician's sounds, daily goal and approved interests", claimed.json.claimed && plan?.sounds.join() === "S" && plan.repsPerDay === 35 && plan.interests?.join() === "sports,space");
    ok("a sibling cannot read this plan with the first child's ticket", (await get({ childId: "sibling-device" })).status >= 400);
    const enroll = L("app/api/pilot/route.ts");
    refuseStoreCommand = ([op, key]) => op === "HSET" && key === "slp:" + code;
    const unavailable = await call(enroll, "POST", "/api/pilot", { body: { ...creds, age: "6" } });
    refuseStoreCommand = () => false;
    ok("a failed roster save gives the phone a retry", unavailable.status === 503 && unavailable.json.ok === false);
    const enrolled = await call(enroll, "POST", "/api/pilot", { body: { ...creds, age: "6" } });
    ok("a second enrollment delivers one family to the dashboard", enrolled.json.ok === true && hash("slp:" + code).size === 1);
    await Promise.all([3, 11, 7].map(reps => get({ forId: plan?.id, reps })));
    await get({ forId: plan?.id, reps: 7 });
    const roster = (await call(R.roster, "GET", "/api/slp", { as: account })).json;
    refuseStoreCommand = ([op, key]) => op === "HGETALL" && key === "slpgone:" + code;
    const interruptedRoster = await call(R.roster, "GET", "/api/slp", { as: account });
    refuseStoreCommand = () => false;
    ok("a partial roster read returns a retry before displaying family records", interruptedRoster.status === 503 && !interruptedRoster.json.kids);
    const saved = roster.kids.find(k => k.childId === childId)?.hw;
    ok("the clinician sees the same preferences and a retry cannot lower today's 11 reps", saved?.hw?.interests?.join() === "sports,space" && Object.values(saved.days).join() === "11");
    const edit = { childId, hw: { useFamilySounds: true, sounds: [], repsPerDay: 0, interests: ["music"] } };
    ok("a different clinician cannot edit this child", (await call(assign, "POST", "/api/slp/homework", { as: SAM, body: edit })).status === 404);
    refuseStoreCommand = ([op, key]) => op === "HSET" && key === "hw:" + code;
    const failedEdit = await call(assign, "POST", "/api/slp/homework", { as: account, body: edit });
    refuseStoreCommand = () => false;
    ok("the SLP sees a failed plan save, and the family keeps its existing plan", failedEdit.status === 503 && (await get()).json.hw.id === plan.id);
    const emptyPlan = await call(assign, "POST", "/api/slp/homework", { as: account, body: { childId, hw: { sounds: ["unknown"] } } });
    ok("an invalid target never silently assigns R or replaces a working plan", emptyPlan.status === 400 && (await get()).json.hw.id === plan.id);
    const replaced = await call(assign, "POST", "/api/slp/homework", { as: account, body: edit });
    const next = (await get({ forId: plan?.id, reps: 99 })).json.hw;
    ok("interests alone leave this family's speech sounds, position and goal alone", replaced.json.ok && next?.interests?.join() === "music" && next.sounds.length === 0 && next.pos === "" && next.repsPerDay === 0);
    const fresh = JSON.parse(hash("hw:" + code).get(childId));
    ok("a delayed report for the old plan cannot earn practice on its replacement", Object.keys(fresh.progress.days).length === 0);
    const dates = L("lib/homework.ts");
    ok("a plan with only interests ends without marking practice as missed", dates.hwStatus(fresh, "2099-01-01") === "ended");
    ok("a future plan waits for its start date", dates.hwStatus(fresh, "2000-01-01") === "scheduled");
    ok("reports use the family's calendar day near midnight", dates.familyDay("2026-04-30", "2026-05-01") === "2026-04-30" && dates.familyDay("2026-05-02", "2026-05-01") === "2026-05-02");
    ok("an impossible or distant report date falls back to today", dates.familyDay("2026-04-31", "2026-05-01") === "2026-05-01" && dates.familyDay("2025-01-01", "2026-05-01") === "2026-05-01");
    await call(assign, "POST", "/api/slp/homework", { as: account, body: { childId, hw: { sounds: [], useFamilySounds: true, repsPerDay: 27 } } });
    const goal = (await get()).json.hw;
    ok("a daily goal alone leaves sounds and game interests with the family", goal.sounds.length === 0 && goal.pos === "" && goal.repsPerDay === 27 && !goal.interests?.length);
    await call(assign, "POST", "/api/slp/homework", { as: account, body: { childId, action: "clear" } });
    ok("clearing the plan removes its interests from the family's next sync", (await get()).json.hw === null);
    delete process.env.GHL_API_TOKEN;
    delete process.env.GHL_LOCATION_ID;
  }

  // ── what the code may never do ──
  ok("no password or hash reaches a log", !ERRS.some((e) => /k7mp|Our Own Words|"hash"|"salt"/.test(e)), ERRS.slice(0, 3));
  const srcs = ["lib/familyLogin.ts", "lib/signups.ts", "app/api/family/login/route.ts", "app/api/family/password/route.ts", "app/api/slp/login/route.ts"].map((f) => noComments(read(f)));
  ok("the new routes never log, and never take the clinic code from the request body",
    srcs.every((s) => !/console\.(log|error|warn)/.test(s)) && !/body\.code|searchParams/.test(srcs[4]) && /readSession\(req\)/.test(srcs[4]));
  ok("the login route mints a ticket only after the password and the cap", (() => { const s = srcs[2]; return s.indexOf("signTicket(") > s.indexOf("verifyLogin(") && s.indexOf("signTicket(") > s.indexOf("countSignup("); })());
  ok("no evaluation words in the new server code", srcs.every((s) => !REGISTER.test(s)));
}
console.error = realErr;

// ═════════════════════════ parts 2 and 3: the pages ═════════════════════════
const PORT = 8411, BASE = "http://127.0.0.1:" + PORT;
const MIME = { html: "text/html", js: "text/javascript", css: "text/css", svg: "image/svg+xml", png: "image/png", jpg: "image/jpeg", webp: "image/webp", woff2: "font/woff2", json: "application/json", webmanifest: "application/manifest+json", wav: "audio/wav", mp3: "audio/mpeg" };
const GOOD = { user: "otter4827", password: "k7mpqx2a" };
const APP_STORE_URL = "https://apps.apple.com/us/app/sona-speech/id6785755867";
let posts = [];
// the dashboard's data: slptest's own fixture, plus a login on one child and one invite
const slpSrc = read("tests/slptest.mjs");
const fixture = () => runInNewContext(slpSrc.slice(slpSrc.indexOf("const day ="), slpSrc.indexOf("// ── mock API:")) + "\nfixture();", { Date });
let DATA = fixture();
const ACCOUNT = { ok: true, email: "rachel@example.com", code: "rachel-k4", familyKey: "ABCD2345", name: "Rachel K", clinic: "Bright Steps", onboarded: true };
const server = createServer((req, res) => {
  const url = new URL(req.url, BASE); let body = "";
  req.on("data", (c) => (body += c));
  req.on("end", () => {
    let j = {}; try { j = JSON.parse(body || "{}"); } catch {}
    const json = (v, status = 200) => { res.writeHead(status, { "content-type": "application/json", "cache-control": "no-store" }); res.end(JSON.stringify(v)); };
    if (url.pathname.startsWith("/api/")) {
      if (req.method !== "GET") posts.push({ path: url.pathname, method: req.method, body: j });
      if (url.pathname === "/api/family/login") {
        if (j.username === "locked1234") return json({ ok: false, valid: false, error: "Too many tries. Wait an hour, or ask your speech therapist for a new password." }, 429);
        const good = String(j.username || "").trim().toLowerCase() === GOOD.user && String(j.password || "").toLowerCase().replace(/[\s-]/g, "") === GOOD.password;
        return json(good ? { ok: true, valid: true, user: GOOD.user, code: "RACHEL-K4", name: "Rachel K", ticket: "TICKET:rachel-k4:" + j.childId, inv: "ABCDEFGHJK23" } : { ok: true, valid: false });
      }
      if (url.pathname === "/api/family/password") {
        if (j.password !== GOOD.password) return json({ ok: false, error: "That current password isn't right." }, 403);
        if (String(j.newPassword || "").length < 8) return json({ ok: false, error: "Use at least 8 characters." }, 400);
        return json({ ok: true });
      }
      if (url.pathname === "/api/slp/covered") return json({ ok: true, covered: true });
      if (url.pathname === "/api/slp/claim") return json({ ok: true, claimed: true, sounds: ["S"], pos: "i" });
      if (url.pathname === "/api/slp/auth/me" || url.pathname === "/api/slp/account") return json(ACCOUNT);
      if (url.pathname === "/api/slp" && req.method === "GET") return json({ ok: true, configured: true, kids: DATA.kids, invites: DATA.invites });
      if (url.pathname === "/api/slp/invite" && req.method === "POST") {
        const invite = { token: "NEWINVITE234", label: j.label, age: j.age || "", sounds: j.sounds || [], pos: j.pos || "mix", repsPerDay: j.repsPerDay || 20, note: "", createdAt: new Date().toISOString(), expiresAt: new Date(Date.now() + 30 * 86400000).toISOString() };
        DATA.invites = [invite, ...DATA.invites];
        return json({ ok: true, invite, link: BASE + "/join.html?slp=RACHEL-K4&k=ABCD2345&inv=NEWINVITE234", emailed: false });
      }
      if (url.pathname === "/api/slp/login" && req.method === "POST") return json({ ok: true, user: j.childId ? "comet5150" : GOOD.user, password: GOOD.password, reset: !!j.childId });
      if (url.pathname === "/api/slp/login" && req.method === "DELETE") return json({ ok: true, removed: true });
      return json({ ok: true });
    }
    const file = path.join(PUB, url.pathname === "/" ? "/index.html" : url.pathname);
    if (!existsSync(file) || !statSync(file).isFile()) { res.writeHead(404); return res.end(); }
    res.writeHead(200, { "content-type": MIME[file.split(".").pop()] || "application/octet-stream" });
    res.end(readFileSync(file));
  });
});
await new Promise((r) => server.listen(PORT, "127.0.0.1", r));
const browser = await chromium.launch(launchOpts());
const sent = (p) => posts.filter((x) => x.path === p);

async function family(o = {}) {
  const context = await browser.newContext({ viewport: o.viewport || { width: 390, height: 844 }, reducedMotion: "reduce", deviceScaleFactor: 2 });
  await context.addInitScript((seed) => {
    if (seed.native) window.Capacitor = { isNativePlatform: () => true };
    // Settings sits behind the grown-ups check (Sona.gateOk): a grown-up has answered it
    if (seed.gate) sessionStorage.setItem("sona.gate.v1", String(Date.now()));
    if (sessionStorage.getItem("__seeded")) return; sessionStorage.setItem("__seeded", "1");
    localStorage.setItem("sona.profile.v1", JSON.stringify(Object.assign({ voiceOn: false, soundOn: false, volume: 0.7 }, seed.profile || {})));
    for (const [k, v] of Object.entries(seed.ls || {})) localStorage.setItem(k, v);
  }, o);
  // destinations past the flow are stubs: nothing here plays a game or opens a mic
  await context.route("**/today.html", (route) => route.fulfill({ status: 200, contentType: "text/html", body: "<p>Home</p>" }));
  const page = await context.newPage(), errors = [];
  page.on("pageerror", (e) => errors.push(e.message));
  return { context, page, errors };
}
async function section(name, fn) { posts = []; DATA = fixture(); try { await fn(); } catch (e) { ok(name + " completes", false, String(e && e.stack || e).slice(0, 400)); } }
const box = (page, sel) => page.evaluate((s) => { const e = document.querySelector(s); if (!e) return null; const r = e.getBoundingClientRect(); return { x: r.x, y: r.y, w: r.width, h: r.height, bottom: r.bottom, right: r.right, shown: !e.hidden && getComputedStyle(e).display !== "none" && r.height > 0 }; }, sel);

try {
  // ── the first screen: two choices, Get started and "I have a login" (18 Nov 2026) ──
  for (const viewport of [{ width: 390, height: 844 }, { width: 375, height: 667 }, { width: 320, height: 568 }, { width: 820, height: 1180 }]) {
    await section("the hello at " + viewport.width, async () => {
      const { context, page, errors } = await family({ viewport });
      await page.goto(BASE + "/onboarding.html");
      await page.waitForFunction(() => document.body?.dataset.setupScreen === "welcome");
      await page.waitForTimeout(150);
      const tag = viewport.width + "x" + viewport.height + ": ";
      const link = await box(page, "#loginLink"), btn = await box(page, "#nextBtn"), art = await box(page, ".studio-welcome-art");
      const words = await page.evaluate(() => [".studio-kicker", ".welcome-brand"].map((s) => { const r = document.querySelector(s).getBoundingClientRect(); return { x: r.x, y: r.y, right: r.right, bottom: r.bottom }; }));
      const clear = (a, b) => a.right <= b.x + 0.5 || b.right <= a.x + 0.5 || a.bottom <= b.y + 0.5 || b.bottom <= a.y + 0.5;
      const text = (await page.locator("#loginLink").innerText()).replace(/\s+/g, " ").trim();
      ok(tag + "the hello's second choice is a button under the picture, above Get started, opening the login form",
        !!link && link.shown && text === (viewport.width < 360 ? "I have a login" : "I have a login from my speech therapist") &&
        (await page.locator("#loginLink").getAttribute("href")) === "/join.html?login=1" &&
        link.y >= art.bottom - 0.5 && link.bottom <= btn.y + 0.5, { text, link, art, btn });
      ok(tag + "…a big touch target on one line, as wide as Get started, over none of the hello's words, with nothing to scroll",
        link.h >= 48 && link.h <= 60 && Math.abs(link.w - btn.w) < 2 && Math.abs(link.x - btn.x) < 2 && words.every((w) => clear(link, w)) && art.bottom <= btn.y + 0.5 &&
        await page.evaluate(() => { const ob = document.querySelector(".ob"); const l = document.getElementById("loginLink"); return ob.scrollHeight <= ob.clientHeight + 1 && document.documentElement.scrollWidth <= innerWidth + 1 && l.scrollWidth <= l.clientWidth + 1; }), { link, words, art, btn });
      ok(tag + "…a cream pill in action.css's colours, never the teal or coral of Get started",
        await page.evaluate(() => { const l = getComputedStyle(document.getElementById("loginLink")), r = getComputedStyle(document.documentElement); const c = (v) => { const d = document.createElement("i"); d.style.color = v; document.body.appendChild(d); const o = getComputedStyle(d).color; d.remove(); return o; }; return l.backgroundColor === c(r.getPropertyValue("--cream-card")) && l.color === c(r.getPropertyValue("--cream-ink")) && l.backgroundColor !== getComputedStyle(document.getElementById("nextBtn")).backgroundColor; }));
      ok(tag + "…and the hello is still one message with no question", (await page.locator('[data-step="welcome"]').innerText()).indexOf("?") < 0 && (await page.locator("#nextBtn").textContent()) === "Get started");
      await page.locator("#nextBtn").click();
      await page.waitForFunction(() => document.body?.dataset.setupScreen === "name");
      ok(tag + "I have a login belongs to the hello only", await page.locator("#loginLink").isHidden());
      // The footer's button is in the same place on every screen, login
      // button or not, so a double tap on it moves one screen (onboardingtest).
      const btn2 = await box(page, "#nextBtn");
      ok(tag + "…and Get started sits at the height of the next screen's button (Back takes its left there): the login button moves nothing", Math.abs(btn2.y - btn.y) < 1 && Math.abs(btn2.bottom - btn.bottom) < 1, { btn, btn2 });
      if (viewport.width === 390) { await page.locator("#backBtn").click(); await page.waitForFunction(() => document.body?.dataset.setupScreen === "welcome"); await page.screenshot({ path: path.join(OUT, "sona-login-hello.png") }); }
      ok(tag + "no page errors", errors.length === 0, errors);
      await context.close();
    });
  }
  await section("a connected device", async () => {
    const { context, page } = await family({ ls: { "sona.slpok": "RACHEL-K4", "sona.slpunlock": "1" } });
    await page.goto(BASE + "/onboarding.html");
    await page.waitForFunction(() => document.body?.dataset.setupScreen === "name");
    ok("a fresh phone already connected by a login or link starts at its own child setup, never the hello again",
      await page.locator("#loginLink").isHidden() && await page.locator("#backBtn").isHidden() &&
      await page.locator('[data-step="name"] .qh').innerText() === "You're logged in!");
    ok("only the child setup screen is active; the initial hello is hidden",
      await page.locator(".step.on").count() === 1 && await page.locator('[data-step="welcome"]').isHidden());
    await context.close();
  });
  await section("an existing connected child's setup", async () => {
    const { context, page } = await family({ profile: { onboarded: true, childName: "Ava", childAge: "6", focusSounds: ["S"] }, ls: { "sona.slpok": "RACHEL-K4", "sona.slpunlock": "1" } });
    await page.goto(BASE + "/onboarding.html");
    await page.waitForFunction(() => document.body?.dataset.setupScreen === "welcome");
    ok("a connected child already set up keeps the existing rewalk, without a new login confirmation",
      await page.locator("#loginLink").isHidden() && await page.locator('[data-step="name"] .qh').textContent() === "Who's practicing?");
    await context.close();
  });

  // ── the login form ──
  for (const native of [false, true]) await section("logging in (" + (native ? "native family app" : "browser") + ")", async () => {
    const { context, page, errors } = await family({ native });
    await page.goto(BASE + "/onboarding.html");
    await page.waitForFunction(() => document.body?.dataset.setupScreen === "welcome");
    ok("before login, an unconnected family still gets the hello and its login choice", await page.locator("#loginLink").isVisible());
    await page.locator("#loginLink").click();
    await page.waitForFunction(() => location.pathname === "/join.html" && document.getElementById("jLogin").style.display === "block");
    ok("I have a login opens the login form, with the address cleaned at once", (await page.evaluate(() => location.search)) === "" && (await page.locator("#jTitle").textContent()) === "Log in" && await page.locator("#jForm").isHidden());
    ok("…a username box and a password box, with nothing the phone would auto-correct",
      await page.evaluate(() => { const u = document.getElementById("jUser"), p = document.getElementById("jPass"); return u.autocomplete === "username" && u.getAttribute("autocapitalize") === "none" && p.type === "password" && p.autocomplete === "current-password"; }));
    await page.locator("#jUser").fill("otter4827"); await page.locator("#jPass").fill("wrong");
    await page.locator("#jLoginGo").click();
    await page.waitForFunction(() => /don't match/.test(document.getElementById("jLoginStatus").textContent));
    ok("a wrong password says so, and connects nothing", await page.evaluate(() => !localStorage.getItem("sona.slpok") && !localStorage.getItem("sona.login")));
    await page.locator("#jUser").fill(" Otter4827 "); await page.locator("#jPass").fill("K7MP QX2A");
    await page.screenshot({ path: path.join(OUT, "sona-login-form.png") });
    await page.locator("#jLoginGo").click();
    await page.waitForFunction(() => document.getElementById("jConsent").style.display === "block");
    const ls = await page.evaluate(() => Object.fromEntries(Object.keys(localStorage).map((k) => [k, localStorage.getItem(k)])));
    const loginPost = sent("/api/family/login").slice(-1)[0];
    const cid = JSON.parse(ls["sona.pilot.v1"] || "{}").childId;
    ok("the right login connects this device as the clinician's link would", ls["sona.slpok"] === "RACHEL-K4" && ls["sona.slpunlock"] === "1" && ls["sona.slp"] === "RACHEL-K4" && /^TICKET:rachel-k4:/.test(ls["sona.slpticket"] || ""), ls);
    ok("…with the ticket asked for THIS device's own child id", !!cid && loginPost.body.childId === cid && ls["sona.slpticket"] === "TICKET:rachel-k4:" + cid, { cid, body: loginPost.body });
    ok("…keeps the username for Settings, and the password nowhere on the device", ls["sona.login"] === "otter4827" && !Object.values(ls).some((v) => /k7mp\s*qx2a/i.test(String(v))));
    await page.screenshot({ path: path.join(OUT, "sona-login-share.png") });
    ok("…and then asks the same sharing question, naming the clinician", /Rachel K/.test(await page.locator("#jMsg").textContent()) && await page.locator("#jYes").isVisible() && await page.locator("#jNo").isVisible());
    ok("logging in is not saying yes: nothing is enrolled or claimed before the answer", sent("/api/slp/claim").length === 0 && sent("/api/pilot").length === 0);
    await page.locator("#jYes").click();
    await page.waitForFunction(() => document.getElementById("jEmail").style.display === "block");
    await page.waitForTimeout(300);
    const claim = sent("/api/slp/claim")[0];
    ok("a yes claims the invite the login was made for, with this device's ticket and child id",
      !!claim && claim.body.inv === "ABCDEFGHJK23" && claim.body.code === "RACHEL-K4" && claim.body.childId === cid && claim.body.ticket === "TICKET:rachel-k4:" + cid, claim);
    await page.locator("#jEmailGo").click();
    await page.waitForFunction(() => location.pathname === "/onboarding.html");
    await page.waitForFunction(() => document.body?.dataset.setupScreen === "name");
    ok("a successful login goes straight to child setup with confirmation, never back to the first screen",
      await page.locator('[data-step="name"] .qh').innerText() === "You're logged in!" &&
      await page.locator("#loginLink").isHidden() && await page.locator("#backBtn").isHidden());
    ok("…shows exactly one active screen, with the first-screen artwork and buttons hidden",
      await page.locator(".step.on").count() === 1 && await page.locator('[data-step="welcome"]').isHidden());
    const setup = await page.evaluate(() => ({ order: ORDER.slice(), planMoment: PLAN_MOMENT, profile: Sona.getProfile(), childId: (Sona.pilotInfo() || {}).childId, user: Sona.loginUser(), ticket: localStorage.getItem("sona.slpticket") }));
    ok("…keeps the login, this phone's child id and ticket after the navigation",
      setup.user === GOOD.user && setup.childId === cid && setup.ticket === ls["sona.slpticket"], setup);
    ok("…still asks the child's details and local questions, without the sales screens or a made-up completed profile",
      ["name", "interests", "therapy", "sounds", "minutes", "updates", "ready", "mic"].join() === setup.order.join() &&
      !setup.planMoment && !setup.profile.onboarded && !setup.profile.childName && await page.locator("#obName").inputValue() === "", setup);
    ok("no page errors", errors.length === 0, errors);
    await context.close();
  });
  for (const native of [false, true]) await section("a returning family's login (" + (native ? "native family app" : "browser") + ")", async () => {
    const { context, page, errors } = await family({ native, profile: { onboarded: true, childName: "Ava", childAge: "6", focusSounds: ["S"] } });
    await page.goto(BASE + "/join.html?login=1");
    await page.locator("#jUser").fill(GOOD.user); await page.locator("#jPass").fill(GOOD.password);
    await page.locator("#jLoginGo").click();
    await page.locator("#jConsent").waitFor({ state: "visible" });
    await page.locator("#jNo").click();
    await page.locator("#jEmail").waitFor({ state: "visible" });
    await page.locator("#jEmailGo").click();
    await page.waitForURL("**/today.html");
    const kept = await page.evaluate(() => ({ profile: JSON.parse(localStorage.getItem("sona.profile.v1")), user: localStorage.getItem("sona.login"), ticket: localStorage.getItem("sona.slpticket") }));
    ok("an already set-up family goes Home after login, keeping its own child and the new connection",
      kept.profile.onboarded && kept.profile.childName === "Ava" && kept.user === GOOD.user && /^TICKET:rachel-k4:/.test(kept.ticket || ""), kept);
    ok("…a no still claims and shares nothing, with no page errors", sent("/api/slp/claim").length === 0 && sent("/api/pilot").length === 0 && kept.profile.slpShare === false && errors.length === 0, errors);
    await context.close();
  });
  await section("an interrupted family-plan connection", async () => {
    const { context, page } = await family();
    let claims = 0;
    await page.route("**/api/slp/claim", route => {
      claims++;
      return route.fulfill({ status: claims === 1 ? 503 : 200, json: claims === 1 ? { ok: false } : { ok: true, claimed: true } });
    });
    await page.goto(BASE + "/join.html?login=1");
    await page.locator("#jUser").fill(GOOD.user);
    await page.locator("#jPass").fill(GOOD.password);
    await page.locator("#jLoginGo").click();
    await page.locator("#jYes").click();
    await page.waitForFunction(() => document.querySelector("#jEmail").style.display === "block" || /try again/i.test(document.querySelector("#jYes").textContent));
    const retry = await page.locator("#jYes").isVisible();
    ok("when the plan connection fails the parent sees a retry before any completion message", retry && await page.locator("#jEmail").isHidden());
    if (retry) {
      await page.locator("#jYes").click();
      await page.locator("#jEmail").waitFor();
      ok("the same family can finish the interrupted connection with one enrolment", claims === 2 && sent("/api/pilot").length === 1);
    }
    await context.close();
  });
  await section("saying no", async () => {
    const { context, page } = await family();
    await page.goto(BASE + "/join.html?login=1");
    await page.locator("#jUser").fill("otter4827"); await page.locator("#jPass").fill("k7mpqx2a");
    await page.locator("#jPass").press("Enter");
    await page.waitForFunction(() => document.getElementById("jConsent").style.display === "block");
    await page.locator("#jNo").click();
    await page.waitForTimeout(200);
    ok("a logged-in family who says no shares nothing and claims nothing, and keeps the connection",
      sent("/api/slp/claim").length === 0 && await page.evaluate(() => JSON.parse(localStorage.getItem("sona.profile.v1")).slpShare === false && localStorage.getItem("sona.slpok") === "RACHEL-K4"));
    await context.close();
  });
  await section("a locked username", async () => {
    const { context, page } = await family();
    await page.goto(BASE + "/join.html?login=1");
    await page.locator("#jUser").fill("locked1234"); await page.locator("#jPass").fill("whatever1");
    await page.locator("#jLoginGo").click();
    await page.waitForFunction(() => /Too many tries/.test(document.getElementById("jLoginStatus").textContent));
    ok("too many tries is said in the server's words", /ask your speech therapist for a new password/.test(await page.locator("#jLoginStatus").textContent()));
    await context.close();
  });

  // ── Settings: Your login ──
  await section("settings", async () => {
    const profile = { onboarded: true, childName: "Ava", age: "6", sounds: ["S"] };
    let { context, page, errors } = await family({ profile, gate: true });
    await page.goto(BASE + "/settings.html");
    await page.waitForSelector("#acctCard");
    await page.waitForTimeout(300);
    ok("a device that never logged in shows no login card", (await page.locator("#loginCard").count()) === 1 && await page.locator("#loginCard").isHidden());
    await context.close();
    ({ context, page, errors } = await family({ profile, gate: true, ls: { "sona.login": "otter4827", "sona.slpok": "RACHEL-K4" } }));
    await page.goto(BASE + "/settings.html");
    await page.waitForSelector("#loginCard:not([hidden])");
    ok("a logged-in device shows its username, and no password", (await page.locator("#loginUser").textContent()) === "otter4827" && !/k7mp/i.test(await page.locator("#loginCard").innerText()));
    await page.locator("#loginCard").scrollIntoViewIfNeeded();
    await page.locator("#loginChange").click();
    await page.locator("#loginOld").fill("k7mpqx2a"); await page.locator("#loginNew").fill("short");
    await page.locator("#loginSave").click();
    ok("a new password under 8 characters is caught on the page", /at least 8/.test(await page.locator("#loginMsg").textContent()) && sent("/api/family/password").length === 0);
    await page.locator("#loginOld").fill("wrongpass"); await page.locator("#loginNew").fill("our new words");
    await page.locator("#loginSave").click();
    await page.waitForFunction(() => /isn't right/.test(document.getElementById("loginMsg").textContent));
    ok("a wrong current password is the server's answer", true);
    await page.locator("#loginOld").fill("k7mpqx2a");
    await page.locator("#loginSave").click();
    await page.waitForFunction(() => /Password changed/.test(document.getElementById("loginChange").textContent));
    const pw = sent("/api/family/password").slice(-1)[0];
    await page.locator("#loginCard").screenshot({ path: path.join(OUT, "sona-login-settings.png") });
    ok("the family changes it: the username from the device, the current and the new password", pw.body.username === "otter4827" && pw.body.password === "k7mpqx2a" && pw.body.newPassword === "our new words" && await page.locator("#loginBox").isHidden(), pw);
    ok("…and nothing of either password is kept on the device", !(await page.evaluate(() => Object.values(localStorage).some((v) => /k7mpqx2a|our new words/.test(String(v))))));
    ok("settings has no page errors", errors.length === 0, errors);
    await context.close();
  });

  // ── part 3: the dashboard ──
  async function dash(hash, width = 1280) {
    const context = await browser.newContext({ viewport: { width, height: width < 500 ? 844 : 1000 }, deviceScaleFactor: 2 }), page = await context.newPage(), errors = [];
    page.setDefaultTimeout(3000); page.on("pageerror", (e) => errors.push(e.message));
    await page.addInitScript(() => { window.__copied = []; Object.defineProperty(navigator, "clipboard", { value: { writeText: (s) => (window.__copied.push(s), Promise.resolve()) } }); window.confirm = () => true; });
    await page.goto(BASE + "/slp.html" + hash);
    await page.waitForFunction(() => document.getElementById("sidebarName").textContent === "Rachel K");
    await page.waitForTimeout(150);
    return { context, page, errors };
  }
  await section("make a login when adding a child", async () => {
    for (const width of [1280, 390]) {
      const { context, page, errors } = await dash("#caseload", width);
      const tag = width + "px: ";
      await page.evaluate(() => document.getElementById("clAdd").click());
      await page.waitForSelector("#invComposer", { state: "visible" });
      await page.locator("#invName").fill("MK");
      await page.locator("#invCreate").click();
      await page.waitForSelector("#invResult", { state: "visible" });
      ok(tag + "beside the new child's link: a login for the Sona app", await page.locator("#invMakeLogin").isVisible() && (await page.locator("#invMakeLogin").textContent()) === "Make a login");
      await page.locator("#invMakeLogin").click();
      await page.waitForSelector("#invLoginOut .login-cred");
      const post = sent("/api/slp/login").slice(-1)[0];
      ok(tag + "it asks for a login for exactly that invite", post && post.method === "POST" && JSON.stringify(post.body) === JSON.stringify({ inv: "NEWINVITE234" }), post);
      const panel = await page.locator("#invLoginOut").innerText(), msg = await page.locator("#invLoginOut .login-msg").inputValue();
      ok(tag + "the username and password are shown once, with a ready-to-send message",
        /otter4827/.test(panel) && /k7mpqx2a/.test(panel) && /shows only now/.test(panel) &&
        msg.includes("Username: otter4827") && msg.includes("Password: k7mpqx2a") && /tap Log in on the first screen/.test(msg) && msg.includes(APP_STORE_URL) && /say yes to sharing practice with me/.test(msg), msg);
      ok(tag + "…promising free Premium and every game to every family",
        /free for your family/.test(msg) && /Premium is included through me/.test(msg) && /every game/.test(msg) && !/pilot|trial|forever|unlimited/i.test(msg) && !REGISTER.test(msg), msg);
      await page.locator("#invLoginOut [data-copylogin]").click();
      ok(tag + "Copy login message copies that message", (await page.evaluate(() => window.__copied.slice(-1)[0])) === msg);
      ok(tag + "the button becomes New password", (await page.locator("#invMakeLogin").textContent()) === "New password");
      await page.locator("#invResult").screenshot({ path: path.join(OUT, "sona-slp-make-login-" + width + ".png") });
      ok(tag + "nothing spills sideways", await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1));
      ok(tag + "no page errors", errors.length === 0, errors);
      await context.close();
    }
  });
  await section("pending invites and the child page", async () => {
    DATA.invites[0].login = { user: "otter4827", own: false, createdAt: new Date().toISOString(), usedAt: "" };
    DATA.invites.push({ ...DATA.invites[0], token: "NOLOGIN23456", label: "JT", login: null });
    DATA.kids[0].login = { user: "comet5150", own: true, createdAt: new Date().toISOString(), usedAt: new Date().toISOString() };
    const { context, page, errors } = await dash("#caseload");
    await page.waitForSelector("#invList [data-login]");
    const rows = await page.locator("#invList .kid").allInnerTexts();
    const withLogin = rows.find((t) => /otter4827/.test(t)) || "", without = rows.find((t) => /JT/.test(t)) || "";
    ok("a waiting child with a login shows its username, New password and Delete login", /Login: otter4827/.test(withLogin) && /New password/.test(withLogin) && /Delete login/.test(withLogin) && !/k7mp/.test(withLogin), withLogin);
    ok("…one without offers Make a login", /Make a login/.test(without) && !/Delete login/.test(without), without);
    await page.locator('#invList [data-login="NOLOGIN23456"]').click();
    await page.waitForSelector('#invList [data-loginout="NOLOGIN23456"] .login-cred');
    ok("Make a login on a waiting child shows its login right there", sent("/api/slp/login").slice(-1)[0].body.inv === "NOLOGIN23456" && /k7mpqx2a/.test(await page.locator('#invList [data-loginout="NOLOGIN23456"]').innerText()));
    await page.locator('#invList [data-unlogin="' + DATA.invites[0].token + '"]').click();
    await page.waitForTimeout(200);
    ok("Delete login deletes that invite's login", sent("/api/slp/login").some((p) => p.method === "DELETE" && p.body.inv === DATA.invites[0].token));
    await page.evaluate((id) => { location.hash = "#child/" + id; }, DATA.kids[0].childId);
    await page.waitForSelector("#chLoginCard:not([hidden])");
    const line = await page.locator("#chLoginLine").innerText();
    ok("a child who joined with a login shows it on their page, and says when the family chose their own password",
      /comet5150/.test(line) && /chose their own password/.test(line) && /its own row/.test(line), line);
    await page.locator("#chLoginNew").click();
    await page.waitForSelector("#chLoginOut .login-cred");
    ok("New password on the child page asks for that child", sent("/api/slp/login").slice(-1)[0].body.childId === DATA.kids[0].childId);
    await page.evaluate((id) => { location.hash = "#child/" + id; }, DATA.kids[1].childId);
    await page.waitForTimeout(250);
    ok("a child without a login shows no login card", await page.locator("#chLoginCard").isHidden());
    const removeWords = await page.evaluate(() => document.getElementById("chRemoveDetails").textContent);
    ok("Remove says the login goes too, and still promises nothing on the device is touched",
      /their Sona login/.test(removeWords) && /stops sending you updates/.test(removeWords) && /keeps its own progress on their device/.test(removeWords), removeWords);
    ok("no page errors", errors.length === 0, errors);
    await context.close();
  });
  await section("the dashboard on a phone's home screen", async () => {
    const m = JSON.parse(read("public/slp.webmanifest"));
    ok("the dashboard has its own manifest: Sona SLP, opening the dashboard, in the browser (the sign-in link opens in Safari)",
      m.start_url === "/slp.html" && m.scope === "/slp" && m.display === "browser" && m.short_name === "Sona SLP" && m.icons.every((i) => existsSync(path.join(PUB, i.src.split("?")[0]))), m);
    for (const f of ["public/slp.html", "public/slp-login.html"]) {
      const s = noComments(read(f));
      ok(f + " uses it, with a home-screen icon, and never the full-screen switch",
        /<link rel="manifest" href="\/slp\.webmanifest"/.test(s) && !/href="\/manifest\.webmanifest"/.test(s) && /rel="apple-touch-icon"/.test(s) && !/apple-mobile-web-app-capable/.test(s));
    }
    ok("the family app keeps its own manifest, opening Home", JSON.parse(read("public/manifest.webmanifest")).start_url === "/today.html");
  });
  const loginCode = (noComments(read("public/slp.html")).match(/function loginMsg[\s\S]*?var LAST_INV/) || [""])[0];
  ok("the new copy on the dashboard uses no evaluation words", loginCode.length > 500 && !REGISTER.test(loginCode), loginCode.length);
  ok("the suite is registered in run-all", /"familylogintest\.mjs"/.test(read("tests/run-all.mjs")));
} finally {
  await browser.close();
  server.close();
}
console.log(checks + " checks; " + fails + " failures");
process.exit(fails ? 1 : 0);