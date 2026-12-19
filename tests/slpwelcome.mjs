// Actual opt-in, code and link routes with a local Redis and Resend double.
// The login email IS message one. Never send a second welcome, or take a
// lead, page view, unverified token or report request as enrollment.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const ts = require("typescript");
const { NextRequest } = require("next/server");
const root = fileURLToPath(new URL("../", import.meta.url));
const cache = new Map();
function load(file) {
  if (cache.has(file)) return cache.get(file);
  const out = {};
  cache.set(file, out);
  const js = ts.transpileModule(readFileSync(root + file, "utf8"), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true },
  }).outputText;
  new Function("require", "exports", js)((id) => id.startsWith("@/") ? load(id.slice(2) + ".ts") : require(id), out);
  return out;
}

Object.assign(process.env, {
  VERCEL_ENV: "production", SLP_AUTH_SECRET: "test-secret-only", KV_REST_API_URL: "https://store.invalid",
  KV_REST_API_TOKEN: "test", RESEND_API_KEY: "test", EMAIL_POSTAL: "Test PO Box 1", UNSUB_SECRET: "test-only",
  NURTURE_FROM: "Rachel from Sona <rachel@speaksona.com>", CRON_SECRET: "local-test",
});
for (const k of ["SLP_REVIEW_EMAIL", "SLP_REVIEW_CODE", "GHL_API_TOKEN", "GHL_LOCATION_ID"]) delete process.env[k];
const DAY = 86400000;
const start = Date.parse("2026-12-18T20:00:00Z");
let now = start;
Date.now = () => now;
const data = new Map(), due = new Map(), unsub = new Set(), remote = new Set();
const sent = [], leads = [], unknown = [];
let failSend = 0, failOptOut = false, failContact = false;
function kv([op,key,...a]) {
  switch (op) {
    case "GET": return data.get(key) ?? null;
    case "GETDEL": { const old = data.get(key); data.delete(key); return old ?? null; }
    case "SET": if (a.includes("NX") && data.has(key)) return null; data.set(key,String(a[0])); return "OK";
    case "DEL": return [key,...a].reduce((n,k) => n + Number(data.delete(k)),0);
    case "EVAL":
      if (key.startsWith("-- rl:incr")) return 1;
      if (key.startsWith("-- slpacct:update")) {
        if (data.get(a[1]) !== a[2]) return null;
        data.set(a[1], a[3]);
        return "OK";
      }
      break;
    case "INCR": { const n = Number(data.get(key) || 0) + 1; data.set(key,n); return n; }
    case "EXPIRE": return 1;
    case "SISMEMBER": return failOptOut ? null : Number(unsub.has(a[0]));
    case "SADD": a.forEach(e => unsub.add(e)); return 1;
    case "ZADD": due.set(a[1],Number(a[0])); return 1;
    case "ZREM": return a.reduce((n,k) => n + Number(due.delete(k)),0);
    case "ZRANGEBYSCORE": return [...due].filter(([,t]) => t <= a[1]).map(([e]) => e);
  }
  unknown.push(op); throw new Error("Unexpected store operation " + op);
}
globalThis.fetch = async (url,init) => {
  const u = new URL(url);
  if (u.origin === "https://store.invalid") return Response.json({result:kv(JSON.parse(init.body))});
  if (u.origin === "https://speaksona.com" && u.pathname === "/api/lead") {
    leads.push(JSON.parse(init.body)); return Response.json({ok:true,captured:true});
  }
  if (u.origin === "https://api.resend.com" && u.pathname.startsWith("/contacts/") && init.method === "GET") {
    if (failContact) return new Response(null,{status:503});
    const email = decodeURIComponent(u.pathname.slice(10));
    return remote.has(email) ? Response.json({email,unsubscribed:true}) : new Response(null,{status:404});
  }
  if (u.origin === "https://api.resend.com" && u.pathname === "/emails") {
    if (failSend) return new Response(null,{status:failSend});
    sent.push({...JSON.parse(init.body), key:init.headers["Idempotency-Key"]});
    return Response.json({id:"test"});
  }
  unknown.push(u.origin); throw new Error("Unexpected URL");
};
const auth = load("app/api/slp/auth/request/route.ts");
const verify = load("app/api/slp/auth/verify/route.ts");
const code = load("app/api/slp/auth/code/route.ts");
const request = (path,body) => new NextRequest("https://speaksona.com"+path,{method:"POST",body:JSON.stringify(body)});
const signup = async (email, extra = {}) => (await auth.POST(request("/api/slp/auth/request",{
  email, flow:"free-dashboard", wantCode:true, source:"slp-optin", attrib:{utm_source:"test", child:"NEVER"}, ...extra,
}))).json();
const linkOf = m => m.text.match(/https:\/\/app\.speaksona\.com\/api\/slp\/auth\/verify\?token=[\w-]+/)[0];
const codeOf = m => m.text.match(/\b\d{3} ?\d{3}\b/)[0];
const prove = async m => {
  const r = await code.POST(request("/api/slp/auth/code",{email:m.to[0],code:codeOf(m)}));
  assert.ok(r.headers.get("Set-Cookie")?.includes("slp_session="));
  assert.equal((await r.json()).fresh,true);
};
const dashboard = "Your free Sona dashboard is ready", family = "Send Sona to your first family in 1 minute", creators = "Get paid to post about Sona";
const email = "new@clinic.org";
const response = await signup(" New@Clinic.Org ");
assert.equal(response.sent,true);
assert.equal(response.devLink,null);
assert.equal(response.devCode,undefined);
assert.equal(sent.length,1);
assert.equal(sent[0].subject,dashboard);
assert.ok(sent[0].text.includes("Free for you and every family you work with."));
assert.ok(sent[0].html.includes(linkOf(sent[0])) && sent[0].html.includes(codeOf(sent[0])));
assert.equal(leads.length,1);
assert.ok(leads[0].role === "slp" && leads[0].utm_source === "test" && !JSON.stringify(leads).includes("NEVER"));
assert.ok(!data.has("slpacct:"+email) && due.size === 0);
await prove(sent[0]);
assert.equal(leads.length,1);
assert.ok(JSON.parse(data.get("slpacct:"+email)).crmAt);
assert.equal(due.size,1);
assert.equal([...due.values()][0],start + 2*DAY);
console.log("PASS one free welcome with a real code, link and lead, then enrollment after proof");

const { runSlpWelcome } = load("lib/slpWelcome.ts");
const advance = async days => { now = start+days*DAY; await Promise.all([runSlpWelcome(now),runSlpWelcome(now)]); };
await advance(1);
assert.equal(sent.length,1);
await advance(2);
assert.equal(sent.at(-1).subject,family);
assert.match(sent.at(-1).text,/Add a family[\s\S]*Create login and email it/);
await advance(3);
assert.equal(sent.length,2);
await advance(4);
assert.equal(sent.at(-1).subject,creators);
const creatorHub = load("lib/site.ts").APP_ORIGIN + "/slps#creator";
await advance(9);
assert.equal(sent.length,3);
assert.equal(due.size,0);
for (const m of sent) {
  assert.equal(m.from,process.env.NURTURE_FROM);
  assert.ok(m.key && !m.key.includes(email));
  assert.equal(m.headers["List-Unsubscribe-Post"],"List-Unsubscribe=One-Click");
  const url = m.headers["List-Unsubscribe"].slice(1,-1);
  assert.ok(url.includes(load("lib/nurture.ts").unsubToken(email,"test-only")));
  assert.equal(new URL(url).searchParams.get("e"),email);
  for (const part of [m.text,m.html]) {
    assert.ok(part.includes(process.env.EMAIL_POSTAL) && part.includes("Rachel, MS, CF-SLP") && part.includes(url));
    assert.doesNotMatch(part,/NEVER|Black Friday|Sona Pro|trial|checkout/i);
    assert.doesNotMatch(part,/\$\d/);
    if (m.subject === creators) {
      assert.ok(part.includes(creatorHub) && part.includes("Creator Hub"));
      assert.match(part,/instant/i);
      assert.doesNotMatch(part,/docs\.google\.com|within a week/i);
    }
  }
}
assert.equal(new Set(sent.map(m => m.key)).size,3);
if (process.env.SONA_SHOW_EMAILS === "1") {
  for (const m of sent) {
    const clean = m.text.replace(linkOf(sent[0]), "[single-use dashboard sign-in link]").replace(codeOf(sent[0]), "[six-digit code]").replace(m.headers["List-Unsubscribe"].slice(1,-1), "[personal unsubscribe link]").replace(process.env.EMAIL_POSTAL,"[EMAIL_POSTAL]");
    console.log(m.subject + "\n\n" + clean + "\n");
  }
}
console.log("PASS cron day 2 and 4, overlapping runs, Resend delivery, postal footer and working unsubscribe");

const series = e => sent.filter(m => m.to.includes(e) && [dashboard,family,creators].includes(m.subject));
await signup(email);
assert.equal(series(email).length,3);
assert.ok(sent.at(-1).subject.includes("sign-in code"));
const duplicate = "repeat@clinic.org";
await Promise.all([signup(duplicate), signup(duplicate)]);
assert.equal(series(duplicate).length,1);
assert.equal(due.size,0);
const off = "no@clinic.org";
unsub.add(off); unsub.add("alias@gmail.com"); remote.add("left@clinic.org");
for (const e of [off,"a.lias+tag@gmail.com","left@clinic.org"]) {
  await signup(e);
  assert.equal(series(e).length,0);
  assert.ok(sent.at(-1).subject.includes("sign-in code"));
}
failOptOut = true;
await signup("unknown@clinic.org");
assert.equal(series("unknown@clinic.org").length,0);
failOptOut = false;
failContact = true;
await signup("resend-down@clinic.org");
assert.equal(series("resend-down@clinic.org").length,0);
failContact = false;
assert.equal(due.size,0);
console.log("PASS existing users, retries, pending requests and opt-outs get no new series");

const lost = "lost@clinic.org";
failSend=422;
const n = leads.length;
assert.equal((await signup(lost)).sent,false);
assert.equal(leads.length,n);
failSend=0;
await signup(lost);
const first = sent.at(-1);
assert.equal(first.subject,dashboard);
const verified = await verify.POST(new NextRequest(linkOf(first),{method:"POST"}));
assert.ok(verified.headers.get("Set-Cookie")?.includes("slp_session="));
assert.ok(!data.has("slpsignin:"+lost));
await advance(11);
assert.equal(series(lost).at(-1).subject,family);
remote.add(lost);
await advance(13);
assert.equal(series(lost).length,2);
assert.equal(due.size,0);
const gone = "deleted@clinic.org";
await signup(gone); await prove(sent.at(-1));
data.delete("slpacct:"+gone);
await advance(20);
assert.equal(series(gone).length,1);
assert.equal(due.size,0);
const retry = "retry@clinic.org";
await signup(retry); await prove(sent.at(-1));
failContact = true;
await advance(22);
assert.equal(series(retry).length,1);
failContact = false;
failSend = 503;
await advance(23);
assert.equal(series(retry).length,1);
failSend = 0;
await advance(24);
assert.equal(series(retry).at(-1).subject,family);
assert.equal(series(retry).length,2);
await advance(25);
assert.equal(series(retry).at(-1).subject,creators);
assert.equal(due.size,0);
assert.deepEqual(unknown,[]);
const cron = readFileSync(root+"app/api/cron/nurture/route.ts","utf8");
assert.ok(cron.indexOf("await syncUnsubscribes(") < cron.indexOf("await runSlpWelcome("));
console.log("PASS link verification, provider retry, mid-series unsubscribe, deletion and daily cron");

// A first signup might not finish until a new code is requested days later.
const late = "later@clinic.org";
await signup(late);
await advance(29);
await signup(late); await prove(sent.at(-1));
await advance(31); await advance(33);
assert.deepEqual(series(late).map(m => m.subject), [dashboard, family, creators]);
// A second account creation with the same address cannot restart the campaign.
data.delete("slpacct:" + late);
await signup(late); await prove(sent.at(-1));
await advance(40);
assert.equal(due.size, 0);
assert.equal(series(late).length, 3);
console.log("PASS delayed inbox verification, no re-enrollment on account recreation");

// A code typed on www must set the dashboard's host-only cookie on app.
const endpoint = "https://app.speaksona.com/api/slp/auth/code";
for (const origin of ["https://www.speaksona.com", "https://speaksona.com"]) {
  const options = await code.OPTIONS(new NextRequest(endpoint, {method: "OPTIONS", headers: {origin}}));
  assert.equal(options.status, 204);
  assert.equal(options.headers.get("access-control-allow-origin"), origin);
  assert.equal(options.headers.get("access-control-allow-credentials"), "true");
  await signup(email);
  const r = await code.POST(new NextRequest(endpoint, {method:"POST", headers:{origin},
    body:JSON.stringify({email, code:codeOf(sent.at(-1))})}));
  assert.equal(r.status, 200);
  assert.equal(r.headers.get("access-control-allow-origin"), origin);
  assert.equal(r.headers.get("access-control-allow-credentials"), "true");
  assert.match(r.headers.get("set-cookie"), /^slp_session=.*HttpOnly/);
  assert.doesNotMatch(r.headers.get("set-cookie"), /Domain=/i);
}
for (const origin of ["https://www.speaksona.com.example.org", "http://www.speaksona.com", "https://random.speaksona.com", "null"]) {
  for (const method of ["OPTIONS", "POST"]) {
    const r = await code[method](new NextRequest(endpoint, {method, headers:{origin}}));
    assert.equal(r.status,403);
    assert.ok(!r.headers.has("access-control-allow-origin") && !r.headers.has("set-cookie"));
  }
}
console.log("PASS only the exact Sona homepage origins can redeem codes on the dashboard host");

// Link sign-in may finish on another device, with no access to the original tab.
for (const to of ["creator", "https://example.org", undefined]) {
  const result = await auth.POST(request("/api/slp/auth/request", { email: "apply@clinic.org", wantCode:true, to }));
  assert.equal((await result.json()).sent, true);
  const href = linkOf(sent.at(-1));
  const form = await verify.GET(new NextRequest(href));
  assert.ok((await form.text()).includes(new URL(href).search));
  const done = await verify.POST(new NextRequest(href, {method:"POST"}));
  assert.match(done.headers.get("set-cookie"), /^slp_session=/);
  assert.equal(done.headers.get("location"), "https://app.speaksona.com" + (to === "creator" ? "/slps#creator" : "/slp.html"));
  const again = await verify.POST(new NextRequest(href, {method:"POST"}));
  assert.ok(!again.headers.has("set-cookie"));
}
console.log("PASS single-use links return applicants to Creator Hub and ignore other destinations");
