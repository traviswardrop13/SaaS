// Drive real session, password, ticket, refresh, storage and sharing code.
// Keep both the model and paid services out of this test.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const ts = require("typescript");
const { NextRequest, NextResponse } = require("next/server");
const root = fileURLToPath(new URL("../", import.meta.url));
Object.assign(process.env, {
  SLP_AUTH_SECRET: "mock-signing-key-not-for-live-use", KV_REST_API_URL: "https://store.invalid",
  KV_REST_API_TOKEN: "mock-token", SONA_STUDIO_ENABLED: "1",
});
delete process.env.ANTHROPIC_API_KEY;
globalThis.fetch = async (url, init) => {
  assert.equal(url, process.env.KV_REST_API_URL, "no external network requests");
  return Response.json({ result: await kv(JSON.parse(init.body)) });
};
const data = new Map(), hashes = new Map(), ttls = new Map();
function hash(key) {
  if (!hashes.has(key)) hashes.set(key, new Map());
  return hashes.get(key);
}
let conflict = false;
async function kv([command, key, ...args]) {
  switch (command) {
    case "GET": return data.get(key) ?? null;
    case "MGET": return [key,...args].map(k=>data.get(k) ?? null);
    case "SET": data.set(key, args[0]); return "OK";
    case "HGET": return hash(key).get(args[0]) ?? null;
    case "HGETALL": return [...hash(key)].flat();
    case "HSETNX":
      if (hash(key).has(args[0])) return 0;
      hash(key).set(args[0], args[1]); return 1;
    case "HDEL": return Number(hash(key).delete(args[0]));
    case "HEXISTS": return Number(hash(key).has(args[0]));
    case "EXPIRE": ttls.set(key, args[0]); return 1;
    case "DEL": for (const k of [key, ...args]) data.delete(k); return 1;
    case "EVAL": {
      if (key.startsWith("-- famlogin:update")) {
        const [, login, previous, next] = args;
        if (data.get(login) !== previous) return 0;
        data.set(login, next); return 1;
      }
      if (key.startsWith("-- studio:shelf")) {
        const [, login, shelf, codeKey, index, blocked, previous, raw, next, ttl, owner, field, username, cid] = args;
        assert(ttl > 0 && ttl <= 150 * 86400);
        if ((cid && hash(blocked).has(cid)) || (!cid && !data.has(blocked))) return 0;
        if (conflict || data.get(login) !== previous || (data.get(shelf) || "") !== raw ||
          data.get(codeKey) !== owner || hash(index).get(field) !== username) return 0;
        data.set(shelf, next); ttls.set(shelf, ttl); return 1;
      }
    }
  }
  throw Error("Unexpected store command " + command);
}
let paid = true, dashboard = true, generations = 0, signups = 0;
const owner = "creator@example.test", code = "practice-1", cid = "profile_1", inv = "ABCD2345EJKM";
const modules = new Map(Object.entries({
  "@/lib/proGate": { dashboardGate: async () => dashboard ? null : NextResponse.json({}, { status: 402 }) },
  "@/lib/studioAccess": { clinicianStudioAccess: async () => paid },
  "@/lib/caseload": { covered: async () => true },
  "@/lib/signups": { countSignup: async () => { signups++; return false; } },
  "@/lib/rateLimit": { rateLimit: async () => null },
}));
function load(name) {
  if (!name.startsWith("@/")) return require(name);
  if (name.startsWith("@/public/")) return require(root + name.slice(2));
  if (modules.has(name)) return modules.get(name);
  const source = readFileSync(root + name.slice(2) + ".ts", "utf8");
  const js = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true },
  }).outputText;
  const module = { exports: {} };
  modules.set(name, module.exports);
  new Function("require", "module", "exports", js)(load, module, module.exports);
  return module.exports;
}
const auth = load("@/lib/slpAuth");
const family = load("@/lib/familyLogin"), roster = load("@/lib/roster");
const path = "/api/slp/studio", familyPath = "/api/family/studio";
async function post(url, body, expected, email = owner, origin = "https://app.invalid") {
  const headers = { "Content-Type": "application/json", origin };
  if (email) headers.cookie = "slp_session=" + auth.signSession({ email, iat: Date.now(), exp: Date.now() + 60000 });
  const response = await load("@/app" + url + "/route").POST(new NextRequest("https://app.invalid" + url, {
    method: "POST", headers, body: JSON.stringify(body),
  }));
  assert.equal(response.status, expected, url + " " + (body.action || "") + " returned " + response.status);
  if (expected === 200 && url.endsWith("/studio")) assert.equal(response.headers.get("cache-control"), "no-store");
  return response.json().catch(() => ({}));
}
const create = { action: "create", inv, brief: {
  kind: "book", sound: "R", play: "find", interests: ["space", "lightning"], tone: "adventure", length: 4, revision: 0,
} };
const list = { action: "list", inv };
const login = async (username, password, childId = cid) => (await post("/api/family/login", { username, password, childId }, 200, "")).ticket;
const sync = (ticket, status = 200, overrides = {}) => post(familyPath, { ticket, code, ...overrides }, status, "");
const decoded = token => JSON.parse(Buffer.from(token.split(".")[0], "base64url"));
data.set("slpacct:" + owner, JSON.stringify({ code }));
data.set("slpcode:" + code, owner);
data.set("slpacct:other@example.test", JSON.stringify({ code: "other" }));
data.set("slpcode:other", "other@example.test");
const { user, password, studioRecipient: recipient } = await family.makeLogin(code, owner, { inv }, {}, kv);
data.set(roster.invDataKey(code, inv), JSON.stringify({ token: inv, expiresAt: new Date(Date.now() + 86400000).toISOString() }));
const ticket = await login(user, password);
assert.ok(decoded(ticket).login, "a verified login binds its own shared shelf");
assert(!JSON.stringify(decoded(ticket)).includes((await family.readLogin(user)).hash));
assert(!JSON.stringify(decoded(ticket)).includes(owner));

const studio = load("@/lib/studio"), generate = studio.generateStudio;
studio.generateStudio = async (brief, actor) => {
  assert.equal(actor, owner);
  assert.deepEqual(brief, create.brief);
  generations++;
  return generate(brief, actor);
};
// An open dashboard still has the old name and reference after a second
// tab replaces a login. A reference alone must never pick up the new shelf.
await post(path, list, 409);
await post(path, create, 409);
assert.match(recipient,/^[A-Za-z0-9_-]{43}$/);
assert.notEqual(recipient,decoded(ticket).login.split(".")[1]);
assert.equal((await family.loginsFor(code,kv))["inv:"+inv].studioRecipient,recipient);
list.recipient=create.recipient=recipient;
process.env.SONA_STUDIO_ENABLED = "0";
assert(!("studioRecipient" in (await family.loginsFor(code,kv))["inv:"+inv]));
await post(path, list, 404);
await sync(ticket, 404);
assert(!decoded(await login(user, password)).login);
process.env.SONA_STUDIO_ENABLED = "1";
await post(path, create, 401, "");
await post(path, create, 403, owner, "https://other.invalid");
await post(path, { ...create, cid }, 400);
await post(path, { ...create, brief: {} }, 400);
await post(path, { ...create, brief: { ...create.brief, name: "never send" } }, 400);
data.set("slpsessfrom:" + owner, String(Date.now() + 5000));
await post(path, list, 401);
data.delete("slpsessfrom:" + owner);
await post(path, { ...create, inv: "bad" }, 400);
await post(path, { ...create, code }, 404, "other@example.test");
await post(path, { action: "create", cid: "not-mine", brief: create.brief }, 404);
await sync(auth.signTicket(code, 400, cid), 401);
await sync(ticket + "bad", 401);
await sync(ticket + ".extra", 401);
await sync(auth.signTicket(code, -1, cid, { login: decoded(ticket).login }), 401);
await sync(auth.signTicket(code, 1, cid, { login: decoded(ticket).login, self: true }), 401);
await post(path, { ...list, extra: "x".repeat(33000) }, 413);
await sync(ticket, 401, { code: "other" });
assert.equal(generations, 0);
console.log("PASS disabled routes, origin, session, foreign clinician, binding and field checks");

paid = false;
await post(path, create, 402);
assert.equal((await post(path, list, 200)).canCreate, false);
paid = true;
dashboard = false;
await post(path, create, 402);
assert.equal(generations, 0);
dashboard = true;
const preview = await post(path, create, 200);
assert.equal(preview.source, "guided");
assert.equal(preview.activity.steps.length, 4);
assert(!JSON.stringify(decoded(preview.draft)).includes(owner));
assert.deepEqual((await sync(ticket)).activities, []);
const publish = { action: "publish", inv, recipient, draft: preview.draft };
await post(path, { ...publish, recipient:undefined }, 409);
await post(path, { ...publish, draft: publish.draft + "x" }, 400);
const now = Date.now;
try {
  Date.now = () => now() + 45 * 60000;
  await post(path, publish, 400);
} finally { Date.now = now; }
paid = false;
await post(path, publish, 402);
paid = true;
const otherInv = "ABCDEFGHJKMN";
const otherLogin = await family.makeLogin(code, owner, { inv: otherInv }, {}, kv);
data.set(roster.invDataKey(code, otherInv), data.get(roster.invDataKey(code, inv)).replace(inv, otherInv));
const other = { inv:otherInv, recipient:otherLogin.studioRecipient };
assert.notEqual(other.recipient,recipient);
await post(path, { ...publish, inv:otherInv }, 409);
await post(path, { ...publish, ...other }, 400);
conflict = true;
await post(path, publish, 409);
conflict = false;
assert.deepEqual((await post(path, publish, 200)).activities, [preview.activity]);
assert.deepEqual(await sync(ticket), { ok: true, activities: [preview.activity] });
const beforeJoin = await post(path, { ...create, ...other }, 200);
await post(path, { ...publish, ...other, draft: beforeJoin.draft }, 200);
const secondShelfKey = family.studioShelfKey(code, otherLogin.user);
assert(ttls.get(secondShelfKey) <= 86400);
const otherTicket = await login(otherLogin.user, otherLogin.password, cid);
assert.equal(ttls.get(secondShelfKey), roster.HASH_TTL);
assert.deepEqual((await sync(otherTicket, 200, { user, cid })).activities, [beforeJoin.activity]);
assert.deepEqual((await sync(ticket)).activities, [preview.activity]);
const stored = data.get(secondShelfKey);
data.set(secondShelfKey, JSON.stringify({ ...JSON.parse(stored), createdAt: "expired" }));
assert.deepEqual((await sync(otherTicket)).activities, []);
data.set(secondShelfKey, stored);
data.set("slpcode:" + code, roster.DELETED_CODE);
await sync(otherTicket, 401);
await post(path, list, 404);
data.set("slpcode:" + code, owner);
await family.deleteLogin(code, { inv: otherInv }, kv);
assert(!data.has(secondShelfKey));
await sync(otherTicket, 401);
const replacement = await post("/api/slp/login",{inv:otherInv},200);
assert.equal(replacement.studioRecipient,(await family.loginsFor(code,kv))["inv:"+otherInv].studioRecipient);
assert.notEqual(replacement.studioRecipient,other.recipient);
const count = generations;
await post(path, { ...list, ...other }, 409);
await post(path, { ...create, ...other }, 409);
await post(path, { ...publish, ...other, draft:beforeJoin.draft }, 409);
await post(path, { ...other, action:"remove", id:beforeJoin.activity.id }, 409);
assert.equal(generations,count,"a stale login never triggers generation");
assert.deepEqual((await post(path,{...list, inv:otherInv, recipient:replacement.studioRecipient},200)).activities,[]);
console.log("PASS stale tab cannot read, create, publish or remove on a replacement login");
// A recycled username can outlive the old reference in the clinician's
// index. Neither the dashboard nor login management may treat it as a match.
const staleRef = { cid:"old_profile" };
const index = hash(family.loginIndexKey(code)), oldField=family.refField(staleRef);
index.set(oldField,user);
assert.equal((await family.loginsFor(code,kv))[oldField],undefined,"a stale alias has no login or Studio recipient");
index.set(oldField,user);
const beforeAlias = data.get(family.loginKey(user));
assert.equal(await family.makeLogin(code,owner,staleRef,{},kv),null,"another row cannot reset the active login");
assert.equal(data.get(family.loginKey(user)),beforeAlias);
await family.deleteLogin(code,staleRef,kv);
assert.equal(data.get(family.loginKey(user)),beforeAlias);
assert.deepEqual((await sync(ticket)).activities,[preview.activity],"another row cannot remove the active shelf");
console.log("PASS stale login alias cannot expose, reset or delete another household");
assert.equal(JSON.stringify(await family.readLogin(user)).includes(preview.activity.id), false);
console.log("PASS private preview, expiring signature, cross-family isolation and conditional writes");

// A verified family login does not need to claim an invite to play.
// Simulate the original invite expiring after no progress was shared.
const storedInvite = data.get(roster.invDataKey(code, inv));
data.delete(roster.invDataKey(code, inv));
assert.deepEqual((await sync(ticket)).activities, [preview.activity]);
await post(path, list, 404);
data.set(roster.invDataKey(code, inv), storedInvite);
await family.moveLoginToChild(code, inv, cid, kv);
hash(roster.metaKey(code)).set(cid, "{}");
data.delete(roster.invDataKey(code, inv));
await post(path, list, 404);
const joined = { action: "list", cid, recipient };
assert.equal((await family.loginsFor(code,kv))["cid:"+cid].studioRecipient,recipient);
assert.deepEqual((await post(path, joined, 200)).activities, [preview.activity]);
assert.deepEqual((await sync(ticket)).activities, [preview.activity]);
const second = await login(user, password, "differentPhone");
assert.deepEqual((await sync(second)).activities, [preview.activity]);
const recent = auth.signTicket(code, 1, cid, { login: decoded(ticket).login });
const renewed = (await post("/api/slp/covered", { code, ticket: recent }, 200, "")).ticket;
assert.deepEqual((await sync(renewed)).activities, [preview.activity]);
hash(roster.goneKey(code)).set(cid, "gone");
assert.deepEqual((await sync(ticket)).activities, [preview.activity], "withdrawing progress does not revoke published activities");
await post(path, joined, 404);
hash(roster.goneKey(code)).delete(cid);
// The phone changing its own password keeps its original child and expiry.
// The change is not a new enrollment. No old ticket can read the shelf.
const initialCount = signups;
const change = (current, replacement, token, status=200) => post("/api/family/password",
  {username:user,password:current,newPassword:replacement,ticket:token},status,"");
await change("wrong pass", "new passphrase", recent, 403);
const rotation = await change(password, "new passphrase", recent);
assert.ok(rotation.ticket, "a password change must refresh the bound Studio ticket");
assert.deepEqual(Object.keys(rotation).sort(), ["ok", "ticket"]);
const afterChange = decoded(rotation.ticket);
assert.notEqual(afterChange.login, decoded(recent).login);
assert.deepEqual({...afterChange,login:decoded(recent).login},decoded(recent));
assert.deepEqual((await sync(rotation.ticket)).activities, [preview.activity]);
for (const old of [recent, renewed, second, ticket]) await sync(old, 401);
assert.equal(signups, initialCount);
let currentPassword = "new passphrase";
for (const [i, token] of [
  ticket, auth.signTicket(code, 1, cid), auth.signTicket(code, 1, cid, {self:true}),
  "invalid", undefined, auth.signTicket(code, 1, cid, {login:decoded(otherTicket).login}),
  null, 42,
].entries()) {
  const nextPassword = "replacement number " + i;
  assert.deepEqual(await change(currentPassword, nextPassword, token), {ok:true}, "do not upgrade another credential");
  currentPassword = nextPassword;
}
for (const [i, makeInvalid] of [
  proof => auth.signTicket(code,-1,cid,{login:proof}),
  proof => auth.signTicket("another-code",1,cid,{login:proof}),
  proof => auth.signTicket(code,1,"",{login:proof}),
  proof => auth.signTicket(code,1,cid,{login:proof}) + ".junk",
].entries()){
  const current = await family.verifyLogin(user,currentPassword);
  const token = makeInvalid(family.studioLoginProof(current.rec));
  const nextPassword = "case number " + i;
  assert.deepEqual(await change(currentPassword, nextPassword, token), {ok:true});
  currentPassword = nextPassword;
}
assert.equal(signups, initialCount);
console.log("PASS password rotation preserves the bound shelf without a new signup or wider access");
const reset = await post("/api/slp/login",{childId:cid},200);
assert.equal(reset.studioRecipient,recipient,"the login survives a password rotation");
await sync(ticket, 401);
const updated = await login(user, reset.password);
assert.deepEqual((await sync(updated)).activities, [preview.activity]);
console.log("PASS invite claim, second device, ticket renewal, removal and password rotation");

// Exercise the upgrade with an existing book on the same family shelf.
// The signature protects the vehicle, difficulty and destination, too.
const originalBrief = create.brief;
for (let i = 1; i < 8; ++i) {
  if (i <= 2) {
    create.brief = {...originalBrief, kind:"game", play:i===1?"world":"color", length:6,
      interests:["puppies","soccer"], design:{vehicle:"train", palette:"mint", mission:"rescue", hero:"panda", difficulty:"regular"}};
    await post(path, { ...joined, action: "create", brief: {...create.brief, paints: {window:2}} }, 400);
  } else create.brief = originalBrief;
  const { draft } = await post(path, { ...joined, action: "create", brief: create.brief }, 200);
  await post(path, { ...joined, action: "publish", draft }, 200);
}
const delivered = (await sync(updated)).activities;
assert.equal(delivered.length, 8);
for(const mode of ["world","color"]) {
  const a = delivered.find(x=>x.play===mode);
  assert.equal(a.design.vehicle,"train");
  assert.equal(a.buddy,"panda");
  assert.equal(a.steps.length,6);
  assert.ok(!("paints" in a));
}
console.log("PASS book, adventure and coloring album on the same family login");
await post(path, { ...joined, action: "create", brief: create.brief }, 409);
assert.equal(generations, 9);
paid = dashboard = false;
const removed = await post(path, { ...joined, action: "remove", id: preview.activity.id }, 200);
assert.equal(removed.activities.length, 7);
assert.equal(removed.canCreate, false);
assert(!removed.activities.some(a => a.id === preview.activity.id));
await family.deleteLogin(code, { cid }, kv);
await sync(updated, 401);
assert(!data.has(family.studioShelfKey(code, user)));
console.log("PASS eight-item limit, plan-independent revocation and login deletion");
