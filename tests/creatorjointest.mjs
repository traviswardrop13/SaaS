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
  if (op === "EVAL" && key.startsWith("-- creator:approve")) {
    const [n, people, grant, removed, account, from, email, time, profile, now] = args;
    assert.deepEqual([n,people,grant,removed,account,from],
      [5,"creator:members","creator:approved:"+email,"creator:removed:"+email,"slpacct:"+email,"slpsessfrom:"+email]);
    if (get(removed) !== null) return -2;
    if (!get(account) || JSON.parse(get(account))?.email !== email || !(Number(get(from)) > 0 && Number(get(from)) <= now)) return -1;
    const previous = members.has(email) && JSON.parse(members.get(email));
    if (previous?.removed) return -2;
    if (previous || get(grant)) return previous && previous.approvedAt === get(grant) ? get(grant) : -3;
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
const profile = {action:"approve", email, handle:"@practice", reviewed:true};
const headers = {"x-founder-key":env.FOUNDER_KEY};
const login = iat => "slp_session=" + auth.signSession({email,iat,exp:start+60000});
const me = {cookie:login(start)};
function request(body, extra=me, path="/api/slp/creator") {
  return new Request(origin + path, {method:body?"POST":"GET",
    headers:{origin, "content-type":"application/json", ...extra}, body:JSON.stringify(body)});
}
const admin = (body, extra=headers) => request(body, extra, "/api/founders/creators");
const approval = (changes={}, extra=headers) => founder.POST(admin({...profile,...changes},extra));
assert.equal(creator.POST,undefined,"A clinician cannot approve their own application.");
assert.equal((await creator.GET(request(undefined, {}))).status, 401);
assert.equal((await creator.GET(request())).status, 401);
assert.equal((await approval({},me)).status,401);
assert.equal((await approval({}, {...headers,origin:"https://other.invalid"})).status,403);
assert.equal((await approval()).status,409,"There must already be a Sona account.");
db.set("slpacct:"+email, JSON.stringify({email,code:""}));
assert.equal((await creator.GET(request())).status, 401);
assert.equal((await approval()).status,409,"An unverified account cannot earn.");
db.set("slpsessfrom:"+email,String(start+60000));
assert.equal((await approval()).status,409);
db.set("slpsessfrom:"+email, String(start));
assert.equal((await creator.GET(request(undefined,{cookie:login(start-1)}))).status, 401);
const before = await (await creator.GET(request())).json();
assert.equal(before.approved,false);
assert.ok(!before.hooks && !before.trends && before.pay.bonusHours > 0);
for (const invalid of [{reviewed:false},{reviewed:undefined},{reviewed:"true"},{email:"invalid"},{handle:"@bad name"},{handle:17}]) {
  assert.equal((await approval(invalid)).status,400);
}
offline = true;
assert.equal((await approval()).status,503);
offline = false;
assert.equal(members.size,0);
const first = await (await approval({email:" "+email.toUpperCase()+" ",approvedAt:"2020",handle:"practice"})).json();
assert.equal(first.ok,true);
const approved = await (await creator.GET(request())).json();
assert.equal(approved.approved,true);
assert.equal(approved.hooks.length,100);
assert.equal(approved.approvedAt,first.approvedAt);
assert.ok(Date.parse(first.approvedAt)>=start);
assert.equal(db.get("creator:approved:"+email),first.approvedAt);
const member = members.get(email);
assert.equal(JSON.parse(member).source,"google-form");
assert.equal(JSON.parse(member).agreementConfirmedAt,first.approvedAt);
assert.equal((await (await approval({handle:"changed"})).json()).approvedAt,first.approvedAt);
assert.equal(members.get(email),member,"Repeat approvals cannot change the member or restart the first bonus clock.");
db.delete("creator:approved:"+email);
assert.equal((await approval()).status,503,"An inconsistent grant never starts a new clock.");
assert.ok(!db.has("creator:approved:"+email));
db.set("creator:approved:"+email,first.approvedAt);
const app = await (await creator.GET(request(undefined,{...me,"user-agent":"SonaSLPApp/2 SonaCreatorHub/1"}))).json();
assert.equal(app.approvedAt,first.approvedAt);
assert.equal((await founder.GET(admin(undefined,me))).status,401);
const list = await (await founder.GET(admin())).json();
assert.equal(list.creators.length,1);
assert.equal(list.creators[0].email,email);
assert.equal(list.creators[0].handle,profile.handle);
const remove = {action:"remove", email};
assert.equal((await founder.POST(admin(remove,me))).status,401);
assert.equal((await founder.POST(admin(remove))).status,200);
assert.equal(db.has("creator:approved:"+email),false);
const revoked = await (await creator.GET(request())).json();
assert.ok(revoked.removed && !revoked.approved && !revoked.hooks);
assert.equal((await approval()).status,403);
db.delete("creator:removed:"+email);
assert.equal((await approval()).status,403,"A removed member cannot be restored by a stale form.");
const other = "other@example.org";
db.set("slpacct:"+other,JSON.stringify({email:other}));
db.set("slpsessfrom:"+other,String(start));
assert.equal((await approval({email:other,handle:undefined})).status,200,"A handle is optional.");
assert.equal(JSON.parse(members.get(other)).handle,"");
offline=true;
assert.equal((await creator.GET(request())).status,503);
console.log("Verified account, founder review, restricted creator access, fixed clock, outages and removal passed.");
