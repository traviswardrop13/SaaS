// Real founder, login, and creator access handlers. Only the mail and KV
// transports are fake; no token or message can leave this test.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import ts from "typescript";

const env = {
  FOUNDER_KEY: "founder-in-test-only", SLP_AUTH_SECRET: "test-secret", VERCEL_ENV: "production",
  KV_REST_API_URL: "https://kv.invalid", KV_REST_API_TOKEN: "test", RESEND_API_KEY: "test",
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

const db = new Map(), applicants = new Map(), emails = [], crmRoles = [];
let mailCode = 200, unavailable = false;
function kv([cmd, key, ...args]) {
  const get = k => db.get(k) ?? null;
  if (cmd === "GET") return get(key);
  if (cmd === "GETDEL") { const v = get(key); db.delete(key); return v; }
  if (cmd === "MGET") return [key, ...args].map(get);
  if (cmd === "SET") {
    if (args.includes("NX") && db.has(key)) return null;
    db.set(key, args[0]); return "OK";
  }
  if (cmd === "DEL") return [key, ...args].filter(k => db.delete(k)).length;
  if (cmd === "INCR" || cmd === "EXPIRE" || key.startsWith("-- rl:incr")) return 1;
  if (cmd === "HGETALL") return [...applicants].flat();
  if (cmd === "HSETNX") {
    if (applicants.has(args[0])) return 0;
    applicants.set(args[0], args[1]); return 1;
  }
  if (key.startsWith("-- slpacct:update")) {
    if (get(args[1]) !== args[2]) return null;
    db.set(args[1], args[3]); return "OK";
  }
  if (key.startsWith("-- creator:approve")) {
    const [, , grant, token, email] = args, status = applicants.get(email);
    if (!status) return -1;
    if (status !== "waiting" && status !== "failed") return 0;
    db.set(grant, "1"); db.set(token, email); applicants.set(email, "pending");
    return 1;
  }
  if (key.startsWith("-- creator:delivery")) {
    const [, , token, email, status] = args;
    if (status === "failed") db.delete(token);
    applicants.set(email, status); return 0;
  }
  throw new Error("Unexpected store command " + cmd);
}
async function fakeFetch(url, opts) {
  if (url === env.KV_REST_API_URL) {
    if (unavailable) return new Response(null, { status: 503 });
    return Response.json({ result: kv(JSON.parse(opts.body)) });
  }
  if (url === origin + "/api/lead") {
    const lead = JSON.parse(opts.body);
    crmRoles.push(lead.role);
    return Response.json({ captured: true });
  }
  if (url === "https://api.resend.com/emails") {
    emails.push({ ...JSON.parse(opts.body), dedupe: opts.headers["Idempotency-Key"] });
    return Response.json({ id: "test" }, { status: mailCode });
  }
  throw new Error("Unexpected network request");
}

const origin = "https://app.speaksona.com";
const auth = load("@/lib/slpAuth"), verify = load("@/app/api/slp/auth/verify/route");
const req = (headers = {}) => new Request(origin + "/api/slp/creator", { headers });
const post = (url, body, headers) => new Request(url, {
  method: "POST", headers: { origin, ...headers }, body: JSON.stringify(body),
});
const verifyPost = url => verify.POST(post(url));
const signed = (email, iat = Date.now()) => "slp_session=" + auth.signSession({ email, iat, exp: Date.now() + 60000 });

// An approved applicant can ask for a fresh sign-in link after missing
// the first one. Their first click must never start a paid-plan checkout.
const renewed = "renewed@clinic.example";
db.set("creator:approved:" + renewed, "1");
db.set("slptok:" + auth.hashToken("renew"), renewed);
const renewedResponse = await verifyPost(origin + "/api/slp/auth/verify?token=renew");
assert.equal(renewedResponse.headers.get("location"), origin + "/slp.html#creator");

const { creatorSession } = load("@/lib/creatorAccess");
const founders = load("@/app/api/founders/creators/route");
const email = "creator@clinic.example", url = origin + "/api/founders/creators";
const headers = { "x-founder-key": env.FOUNDER_KEY };
const call = (action, address = email, extra = {}) => founders.POST(post(url, { action, email: address }, { ...headers, ...extra }));
assert.equal((await founders.GET(new Request(url + "?key=" + env.FOUNDER_KEY))).status, 401);
assert.equal((await call("add", email, { "x-founder-key": "" })).status, 401);
assert.equal((await call("add", email, { origin: "https://wrong.example" })).status, 403);
assert.equal((await call("add", "a@b.org,another@b.org")).status, 400);
assert.equal((await call("approve")).status, 404);
assert.deepEqual((await (await call("add", " CREATOR@clinic.EXAMPLE ")).json()).applicants,
  [{ email, approved: false, mailStatus: "waiting" }]);
assert.equal(emails.length, 0);
assert.equal(db.has("creator:approved:" + email), false);

await Promise.all([call("approve"), call("approve")]);
await call("add"); await call("approve");
const rows = await founders.GET(new Request(url, { headers }));
assert.equal(rows.headers.get("cache-control"), "no-store");
assert.deepEqual((await rows.json()).applicants, [{ email, approved: true, mailStatus: "sent" }]);
assert.equal(emails.length, 1);
assert.deepEqual(emails[0].to, [email]);
assert.equal(emails[0].subject, "You're in! Open your Creator Hub");
assert.ok(emails[0].dedupe && !emails[0].dedupe.includes(email));
const link = emails[0].html.match(/href="([^"]+)"/)[1];
assert.ok(link.startsWith(origin + "/api/slp/auth/verify?token="));
assert.ok(emails[0].text.includes(link));
assert.equal((await verify.GET(new Request(link))).status, 200);
assert.equal(await creatorSession(req({ cookie: signed(email) })), null, "unverified inbox");
const verified = await verifyPost(link);
assert.equal(verified.headers.get("location"), origin + "/slp.html#creator");
assert.equal((await verifyPost(link)).headers.get("set-cookie"), null, "one-use link");
const cookie = verified.headers.get("set-cookie").split(";")[0];
assert.deepEqual(await creatorSession(req({ cookie })), { email, approved: true });
assert.equal(await creatorSession(req({ cookie, "user-agent": "SonaSLPApp/1" })), null);
assert.equal(await creatorSession(req({ cookie, origin: "https://wrong.example" })), null);
assert.equal(await creatorSession(req({ cookie: signed(email, 1) })), null, "old cookie");
assert.equal(await creatorSession(req({ cookie: "slp_session=%" })), null);
assert.equal(await creatorSession(req()), null);
const other = "other@clinic.example";
db.set("slpsessfrom:" + other, "1"); db.set("slpacct:" + other, JSON.stringify({ email: other }));
assert.deepEqual(await creatorSession(req({ cookie: signed(other) })), { email: other, approved: false });
unavailable = true;
await assert.rejects(() => creatorSession(req({ cookie })));
assert.equal((await call("approve")).status, 503);
unavailable = false;

await call("add", other);
mailCode = 422;
assert.equal((await (await call("approve", other)).json()).applicants.find(r => r.email === other).mailStatus, "failed");
mailCode = 200;
await call("approve", other);
assert.equal(emails.length, 3);
assert.equal(emails[1].dedupe, emails[2].dedupe);
assert.equal(applicants.get(other), "sent");
assert.equal((await creatorSession(req({ cookie: signed(other) }))).approved, true);

const byCode = "bycode@clinic.example";
db.set("creator:approved:" + byCode, "1");
await load("@/lib/slpSignIn").storeSignInCode(byCode, "123456", byCode, "slptok:bycode");
const code = await load("@/app/api/slp/auth/code/route").POST(post(origin + "/api/slp/auth/code", { email: byCode, code: "123456" }));
assert.deepEqual(await code.json(), { ok: true, fresh: false, creator: true });
assert.deepEqual(crmRoles, ["slp", "slp", "slp"], "account creation excludes the parent nurture series");

const deleteKeys = ["creator:approved:" + email, "creator:steps:" + email, "{creator-videos}:by:" + email];
deleteKeys.forEach(k => db.set(k, "1"));
db.set("{creator-videos}:all", "payment history");
const deleted = await load("@/lib/slpDelete").deleteClinicianAccount(email, {
  unsubscribe: async () => {},
  kv: async ([cmd, key, ...args]) => {
    if (key === "creator:applicants" && cmd === "HDEL") return Number(applicants.delete(args[0]));
    if (cmd === "HGETALL") return [];
    if (cmd === "EVAL" || cmd === "SADD") return 1;
    return kv([cmd, key, ...args]);
  },
});
assert.equal(deleted.ok, true);
assert.equal(applicants.has(email), false);
assert.equal(deleteKeys.some(k => db.has(k)), false);
assert.equal(db.get("{creator-videos}:all"), "payment history");
assert.equal(await creatorSession(req({ cookie })), null);
console.log("PASS Creator approvals, one welcome, sign-in, owner and app boundaries, retries");
