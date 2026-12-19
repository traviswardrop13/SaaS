// Run the access handlers against an in-memory store with signed test cookies.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import ts from "typescript";

const env = {
  FOUNDER_KEY: "founder-in-test-only", SLP_AUTH_SECRET: "test-secret", VERCEL_ENV: "production",
  KV_REST_API_URL: "https://kv.invalid", KV_REST_API_TOKEN: "test",
};
const require = createRequire(import.meta.url), cache = new Map();
function load(name) {
  if (!name.startsWith("@/")) return require(name);
  if (cache.has(name)) return cache.get(name);
  const source = readFileSync(new URL("../" + name.slice(2) + ".ts", import.meta.url), "utf8");
  const { outputText } = ts.transpileModule(source, { compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true,
  } });
  const out = {};
  cache.set(name, out);
  new Function("exports", "require", "process", "fetch", outputText)(out, load, { env }, fakeFetch);
  return out;
}

const db = new Map(), members = new Map();
let offline = false;
function command([op, key, ...args]) {
  const get = k => db.get(k) ?? null;
  if (op === "GET") return get(key);
  if (op === "MGET") return [key, ...args].map(get);
  if (op === "HGET") return null;
  if (op === "HGETALL") return [...members].flat();
  if (op === "EVAL" && key.startsWith("-- creator:join")) {
    const [, , grant, removed, account, from, email, time, profile, issued] = args;
    if (!get(account) || !get(from) || Number(get(from)) > issued || get(removed)) return -1;
    if (get(grant)) return get(grant);
    members.set(email, profile);
    db.set(grant, time);
    return time;
  }
  if (op === "EVAL" && key.startsWith("-- creator:remove")) {
    const [, , grant, removed, email] = args;
    if (!members.has(email)) return 0;
    db.set(removed, "1");
    db.delete(grant);
    members.set(email, JSON.stringify({ ...JSON.parse(members.get(email)), removed: true }));
    return 1;
  }
  throw new Error("Unexpected command " + op);
}
async function fakeFetch(url, opts) {
  assert.equal(url, env.KV_REST_API_URL);
  return offline ? new Response(null, {status:503}) : Response.json({result:command(JSON.parse(opts.body))});
}
const auth = load("@/lib/slpAuth"), creator = load("@/app/api/slp/creator/route");
const founder = load("@/app/api/founders/creators/route");
const origin = "https://app.speaksona.com", email = "creator@clinic.example", start = Date.now();
const profile = {role:"SLP", platform:"Instagram", followers:"0–999", handle:"@practice", agree:true};
const headers = {"x-founder-key":env.FOUNDER_KEY};
const login = iat => "slp_session=" + auth.signSession({email,iat,exp:start+60000});
const me = {cookie:login(start)};
function request(body, extra=me) {
  return new Request(origin + "/api/slp/creator", {method:body?"POST":"GET",
    headers:{origin, "content-type":"application/json", ...extra}, body:JSON.stringify(body)});
}
assert.equal((await creator.GET(request(undefined, {}))).status, 401);
assert.equal((await creator.GET(request())).status, 401);
db.set("slpacct:"+email, JSON.stringify({email,code:""}));
assert.equal((await creator.GET(request())).status, 401);
db.set("slpsessfrom:"+email, String(start));
assert.equal((await creator.GET(request(undefined,{cookie:login(start-1)}))).status, 401);
const before = await (await creator.GET(request())).json();
assert.equal(before.approved,false);
assert.ok(!before.hooks && !before.trends && before.pay.bonusHours > 0);
for (const invalid of [{agree:false},{platform:"x"},{handle:"@bad name"},{followers:"some"},{role:"guest"}]) {
  assert.equal((await creator.POST(request({...profile,...invalid}))).status,400);
}
assert.equal((await creator.POST(request(profile,{...me,origin:"https://other.invalid"}))).status,401);
assert.equal(members.size,0);
const first = await (await creator.POST(request({...profile,email:"other@example.org",approvedAt:"2020"}))).json();
assert.equal(first.approved,true);
assert.equal(first.hooks.length,100);
assert.ok(Date.parse(first.approvedAt)>=start);
assert.equal(db.get("creator:approved:"+email),first.approvedAt);
assert.equal((await (await creator.POST(request(profile))).json()).approvedAt,first.approvedAt);
const app = await (await creator.GET(request(undefined,{...me,"user-agent":"SonaSLPApp/2 SonaCreatorHub/1"}))).json();
assert.equal(app.approvedAt,first.approvedAt);
assert.equal((await founder.GET(request())).status,401);
const list = await (await founder.GET(request(undefined,headers))).json();
assert.equal(list.creators.length,1);
assert.equal(list.creators[0].email,email);
assert.equal(list.creators[0].handle,profile.handle);
const remove = {action:"remove", email};
assert.equal((await founder.POST(request(remove))).status,401);
assert.equal((await founder.POST(request(remove,headers))).status,200);
assert.equal(db.has("creator:approved:"+email),false);
const revoked = await (await creator.GET(request())).json();
assert.ok(revoked.removed && !revoked.approved && !revoked.hooks);
assert.equal((await creator.POST(request(profile))).status,403);
offline=true;
assert.equal((await creator.GET(request())).status,503);
console.log("Creator access, instant application, fixed clock and founder removal passed.");
