// A clinician's first private dashboard visit through the same APIs as
// the phone. No credentials, requests or mail leave this process.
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
  VERCEL_ENV: "production", SLP_AUTH_SECRET: "test-only",
  KV_REST_API_URL: "https://store.invalid", KV_REST_API_TOKEN: "test",
});
const db = new Map(), unexpected = [];
const get = key => db.get(key) ?? null;
let beforeWrite, unavailable, limited = false;
function kv([op,key,...args]) {
  if (op === "GET") return get(key);
  if (op === "GETDEL") { const result = get(key); db.delete(key); return result; }
  if (op === "MGET") return [key,...args].map(get);
  if (op === "SET") {
    if (args.includes("NX") && db.has(key)) return null;
    db.set(key, args[0]); return "OK";
  }
  if (op === "DEL") return [key,...args].reduce((n,k) => n + Number(db.delete(k)), 0);
  if (op === "INCR") { const n = Number(get(key)) + 1; db.set(key, String(n)); return n; }
  if (op === "EXPIRE") return 1;
  if (op === "EVAL") {
    const n = args[0], keys = args.slice(1,n+1), a = args.slice(n+1);
    if (key.startsWith("-- rl:incr")) return limited ? 10000 : 1;
    if (key.startsWith("-- slpacct:update")) {
      if (get(keys[0]) !== a[0]) return null;
      db.set(keys[0],a[1]); return "OK";
    }
    if (key.startsWith("-- famlogin:update")) {
      if (get(keys[0]) !== a[0]) return 0;
      if (JSON.parse(a[1]).personal && Number(a[2]) !== 0) unexpected.push("personal login expiry");
      db.set(keys[0],a[1]); return 1;
    }
    if (key.startsWith("-- slppersonal:save")) {
      const [acct,idx,login,reverse,fail,cutoff] = keys;
      const [snapshot,user,prev,next,iat] = a;
      if (beforeWrite) { const cb = beforeWrite; beforeWrite = null; cb(keys); }
      if (get(acct) !== snapshot) return 0;
      if (!(Number(get(cutoff)) > 0) || Number(get(cutoff)) > iat) return -1;
      if (prev) {
        if (get(idx) !== user || get(login) !== prev || get(reverse) !== user) return 0;
      } else {
        if (get(idx)) return 0;
        if (get(login) || get(reverse)) return 2;
      }
      db.set(idx,user); db.set(login,next); db.set(reverse,user); db.delete(fail); return 1;
    }
    if (key.startsWith("-- slpdelete:finish")) {
      const [, , ,acct,cutoff, ,grant,removed,idx,login,reverse,fail] = keys;
      if ((get(acct) || "") !== a[2] || (get(idx) || "") !== a[3]) return 0;
      if (login) {
        if (get(login) !== a[4]) return 0;
        if (get(reverse) === a[3]) db.delete(reverse);
        db.delete(login); db.delete(fail);
      }
      db.set(cutoff,a[1]); db.delete(grant); db.delete(removed);
      db.delete(acct); db.delete(idx); return 1;
    }
  }
  unexpected.push(op); throw new Error("Unstubbed command");
}
globalThis.fetch = async (url,init) => {
  if (url !== "https://store.invalid") { unexpected.push("external"); throw new Error("Offline"); }
  const command = JSON.parse(init.body);
  if (unavailable?.(command)) return new Response(null,{status:503});
  return Response.json({result:kv(command)});
};

const login = load("app/api/slp/personal-login/route.ts");
const personal = load("lib/slpPersonalLogin.ts");
const {finishAccountDeletion} = load("lib/slpDelete.ts");
const signInCode = load("lib/slpSignIn.ts");
const redeem = load("app/api/slp/auth/code/route.ts");
const phoneLogin = load("app/api/family/login/route.ts");
const covered = load("app/api/slp/covered/route.ts");
const password = load("app/api/family/password/route.ts");
const origin = "https://app.speaksona.com";
const email = "clinician@example.org", acct = "slpacct:" + email, idx = "slppersonal:" + email;
function post(route,path,body,headers={}) {
  return route.POST(new NextRequest(origin + path, {method:"POST",headers:{origin,"content-type":"application/json",...headers},body:JSON.stringify(body)}));
}
async function dashboard(body={}, headers={}, status=200) {
  const res = await post(login,"/api/slp/personal-login",{email,action:"ensure",...body},{cookie,...headers});
  assert.equal(res.status,status);
  assert.match(res.headers.get("cache-control"),/no-store/);
  const answer = await res.json();
  if(status !== 200) assert.ok(!answer.ok && !answer.user && !answer.password);
  return answer;
}
const signIn = async (user,pw) => (await post(phoneLogin,"/api/family/login",{username:user,password:pw,childId:"device1"})).json();
const access = async ({code,ticket}) => (await post(covered,"/api/slp/covered",{code,ticket})).json();

// Use the six-digit sign-in route's real cookie. Simulate the earlier
// opt-in having stamped the lead so this cannot attempt a CRM request.
db.set("slpcrm:"+email, "already-sent");
const code = signInCode.makeSignInCode();
assert.ok(await signInCode.storeSignInCode(email,code,email,"slptok:local"));
const verified = await post(redeem,"/api/slp/auth/code",{email,code},{origin:"https://www.speaksona.com"});
assert.equal((await verified.json()).fresh,true);
const cookie = verified.headers.get("set-cookie").split(";")[0];
const account = get(acct), cutoff = "slpsessfrom:"+email, issued = get(cutoff);
assert.ok(account && issued && !JSON.parse(account).code && !get(idx));
await dashboard({}, {cookie:"slp_quick=guest"},401);
await dashboard({}, {cookie:"slp_session=%"},401);
await dashboard({}, {origin:"https://www.speaksona.com"},403);
await dashboard({}, {origin:""},403);
await dashboard({}, {"content-type":"text/plain"},415);
await dashboard({email:"other@example.org"},{},409);
await dashboard({action:"reset",user:"someone"},{},409);
await dashboard({action:"other"},{},400);
limited = true; await dashboard({}, {},429); limited = false;
db.set(cutoff,String(Date.now()+5000));
await dashboard({}, {},401);
db.delete(cutoff);
await dashboard({}, {},401);
db.set(cutoff,issued);
assert.equal(get(idx),null);
console.log("PASS guest, foreign origin, stale account, invalid reset, throttling and revoked sessions");

beforeWrite = ([,,key]) => db.set(key,"family login");
const starts = await Promise.all([dashboard(),dashboard()]);
assert.equal(starts.filter(x=>x.password).length,1);
const first = starts.find(x=>x.password);
const user = first.user, key = "famlogin:"+user;
assert.ok(first.ok && /^[a-z0-9]{5,24}$/.test(user) && first.password.length>=8);
assert.equal(starts[0].user,starts[1].user);
const rec = JSON.parse(get(key)), reverse = "slppersonalcode:"+rec.code;
assert.equal(get(idx),user);
assert.equal(get(reverse),user);
assert.equal(get(acct),account);
assert.equal(rec.owner,email);
assert.ok(rec.personal && !rec.cid && !rec.inv && rec.salt && rec.hash && rec.code !== user);
assert.ok(![...db.values()].some(s=>String(s).includes(first.password)));
assert.ok([...db.values()].includes("family login"));
assert.ok(![...db.keys()].some(k=>/^(inv:|slp:|slpcode:|famlogins:)/.test(k)));
assert.ok(await personal.personalLoginActive(rec.code,user));
assert.ok(!await personal.personalLoginActive(rec.code,"someoneelse"));
const signedIn = await signIn(user,first.password);
assert.ok(signedIn.valid && signedIn.ticket && !signedIn.inv);
assert.equal((await access(signedIn)).covered,true);
db.set(acct,JSON.stringify({email,code:"my-clinic",name:"New profile"}));
assert.deepEqual(await dashboard(),{ok:true,user});
console.log("PASS one private login across concurrent starts, collision, app sign-in, coverage and profile edits");

const reset = {action:"reset",user};
await dashboard({...reset,user:"someoneelse"},{},409);
db.set("famloginfail:"+user,"10");
const next = await dashboard(reset);
assert.ok(next.user === user && next.password && next.password !== first.password);
assert.ok(!(await signIn(user,first.password)).valid);
assert.ok((await signIn(user,next.password)).valid);
const own = "Testing my own password!";
const change = await post(password,"/api/family/password",{username:user,password:next.password,newPassword:own});
assert.equal((await change.json()).ok,true);
assert.deepEqual(await dashboard(),{ok:true,user});
assert.ok((await signIn(user,own)).valid);
assert.ok(!(await signIn(user,next.password)).valid);
const previous = get(key);
beforeWrite = () => db.set(cutoff,String(Date.now()+5000));
await dashboard(reset,{},401);
assert.equal(get(key),previous);
db.set(cutoff,issued);
beforeWrite = () => db.set(key,JSON.stringify({...JSON.parse(previous), testChanged:1}));
await dashboard(reset,{},409);
assert.equal(JSON.parse(get(key)).testChanged,1);
db.set(key, previous);
console.log("PASS explicit password replacement, lock reset, phone password change and stale writer protection");

unavailable = () => true;
await assert.rejects(personal.personalLoginActive(rec.code));
await dashboard({}, {},503);
unavailable = undefined;
db.delete(acct);
assert.equal(await personal.personalLoginActive(rec.code),false);
await dashboard({}, {},401);
db.set(acct,account);
// A newer profile cannot be removed using an old snapshot.
assert.equal(await finishAccountDeletion(email,"stale",async cmd=>kv(cmd)),false);
assert.equal(get(acct),account);
assert.equal(get(idx),user);
assert.equal(get(key),previous);
db.set("famloginfail:"+user,"1");
assert.equal(await finishAccountDeletion(email,account,async cmd=>kv(cmd)),true);
for(const k of [acct,idx,key,reverse,"famloginfail:"+user]) assert.equal(get(k),null);
assert.equal((await access(signedIn)).covered,false);
assert.ok(!(await signIn(user,own)).valid);
db.set(acct,account);db.set(idx,user);
const other = JSON.stringify({...rec,owner:"other@example.org"});
db.set(key,other);db.set(reverse,user);
assert.equal(await finishAccountDeletion(email,account,async cmd=>kv(cmd)),true);
assert.equal(get(key),other);assert.equal(get(reverse),user);
assert.equal(get(idx),null);
db.set(acct,account);
db.set("slpsessfrom:"+email,"1");
beforeWrite = () => db.delete(acct);
await dashboard({}, {},409);
assert.equal(get(idx),null);
assert.deepEqual(unexpected,[]);
console.log("PASS outages fail closed, deletion removes access and stale records cannot delete another login");
