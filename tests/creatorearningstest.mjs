// Drive both video routes, with signed sessions and a local-only KV stand-in.
// Hold the clock near a Mountain month boundary to check earned vs paid.
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import ts from "typescript";

const require = createRequire(import.meta.url);
const read = path => readFileSync(new URL("../" + path, import.meta.url));
const env = { FOUNDER_KEY: "test-only-key", SLP_AUTH_SECRET: "test", KV_REST_API_URL: "https://kv.invalid", KV_REST_API_TOKEN: "test" };
let now = Date.parse("2027-01-01T05:00:00Z"); // Dec 31 in Boise
class Clock extends Date {
  constructor(...args) { super(...(args.length ? args : [now])); }
  static now() { return now; }
}
const kv = new Map(), modules = new Map();
const hash = key => {
  if (!kv.has(key)) kv.set(key, new Map());
  return kv.get(key);
};
let offline = false;
function exec([op, key, ...args]) {
  if (op === "GET") return kv.get(key) ?? null;
  if (op === "MGET") return [key, ...args].map(k => kv.get(k) ?? null);
  if (op === "HGET") return hash(key).get(args[0]) ?? null;
  if (op === "HVALS") return [...hash(key).values()];
  if (op === "EVAL" && key.startsWith("-- rl:incr")) return 1;
  assert.equal(op, "EVAL");
  assert.ok(key.startsWith("-- creator-video:save"));
  const [n, ledger, owner, image, id, previous, row, proof, action] = args;
  assert.equal(n, 3);
  if ((hash(ledger).get(id) || "") !== previous) return 0;
  if (previous && !hash(owner).has(id) && action === "submit") return 0;
  if (!proof) kv.delete(image);
  else if (proof !== "keep") kv.set(image, proof);
  hash(ledger).set(id, row);
  if (!previous || hash(owner).has(id)) hash(owner).set(id, row);
  return 1;
}
async function fetch(url, init) {
  assert.equal(url, env.KV_REST_API_URL);
  if (offline) return new Response("", { status: 503 });
  return Response.json({ result: exec(JSON.parse(init.body)) });
}
function load(file) {
  if (!modules.has(file)) {
    const output = {};
    modules.set(file, output);
    const js = ts.transpileModule(read(file + ".ts").toString(), { compilerOptions: {
      module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true,
    } }).outputText;
    new Function("require", "exports", "process", "fetch", "Date", js)(
      s => s.startsWith("@/") ? load(s.slice(2)) : require(s), output, { env }, fetch, Clock);
  }
  return modules.get(file);
}
const creator = load("app/api/slp/creator/videos/route");
const founder = load("app/api/founders/creator/videos/route");
const { signSession } = load("lib/slpAuth");
const { videoCents } = load("lib/creatorVideos");
const me = "approved@example.test", other = "other@example.test", pending = "waiting@example.test";
for (const email of [me, other, pending]) {
  kv.set("slpacct:" + email, JSON.stringify({ email }));
  kv.set("slpsessfrom:" + email, "100");
  if (email !== pending) kv.set("creator:approved:" + email, "1");
}
const session = email => ({ cookie: "slp_session=" + signSession({ email, iat: now, exp: now + 3600000 }) });
const key = { "x-founder-key": env.FOUNDER_KEY };
async function call(route, headers, body, status = 200, query = "") {
  const origin = "https://speaksona.com";
  const req = new Request(origin + "/videos" + query, {
    headers: { origin, "content-type": "application/json", ...headers },
    method: body ? "POST" : "GET", body: body ? JSON.stringify(body) : undefined,
  });
  const res = await route[req.method](req);
  const result = await res.json();
  assert.equal(res.status, status, result.error || "unexpected response");
  if (status === 200) assert.match(res.headers.get("cache-control"), /no-store/);
  return result;
}
assert.deepEqual([0, 999, 1000, 49999, 50000, 75000, 249999, 250000, 1000000].map(videoCents),
  [0, 0, 200, 9800, 15000, 20000, 20000, 35000, 35000]);
const one = { url: "https://www.tiktok.com/@demo/video/123?share=1", platform: "tiktok", views: 50000, posted: "2026-12-02" };
const submit = (data, status) => call(creator, session(me), { ...one, ...data }, status);
const review = ({ id, version }, action, status, patch = {}) => call(founder, key, { id, version, action, ...patch }, status);
const mine = () => call(creator, session(me));
const all = () => call(founder, key);
await call(creator, {}, one, 401);
await call(creator, session(pending), one, 403);
await call(creator, session(pending), undefined, 403);
await call(creator, { ...session(me), origin: "https://elsewhere.test" }, one, 401);
await call(creator, { ...session(me), "user-agent": "SonaSLPApp/1" }, undefined, 401);
await call(founder, session(me), undefined, 401, "?key=" + env.FOUNDER_KEY);
await call(founder, { ...key, origin: "https://elsewhere.test" }, one, 403);
for (const patch of [
  { posted: "2026-12-01" }, { posted: "2027-01-01" }, { posted: "2026-11-31" },
  { views: -1 }, { views: 0.5 }, { views: "10000" }, { views: null },
  { platform: "x" }, { url: "https://www.tiktok.com.evil.test/@demo/video/123" },
  { url: "javascript:alert(1)" }, { url: "https://tiktok.com/@demo" },
  { screenshot: "data:audio/mp3;base64,AAAA" }, { screenshot: "data:image/jpeg;base64,AAAA" },
]) await submit(patch, 400);
await submit({ screenshot: "z".repeat(530000) }, 413);
assert.deepEqual((await all()).videos, []);
const jpg = "data:image/jpeg;base64," + read("public/slp-shot-practice.jpg").toString("base64");
const { video: first } = await submit({ screenshot: jpg, email: other, status: "paid", cents: 1, child: "secret" });
assert.equal(first.email, me);
assert.equal(first.cents, 15000);
assert.equal(first.status, "submitted");
assert.equal(first.url, one.url.split("?")[0]);
assert.equal(first.screenshot, true);
assert.equal((await mine()).totalCents, 0);
assert.ok(!JSON.stringify(await all()).includes("secret"));
assert.ok(!JSON.stringify(await all()).includes("base64"));
const proof = "?id=" + first.id + "&version=1";
await call(founder, session(me), undefined, 401, proof);
assert.match((await call(founder, key, undefined, 200, proof)).screenshot, /^data:image\/jpeg;base64,\/9j/);
await call(creator, session(other), { ...one, url: "https://tiktok.com/@another/video/123" }, 409);
assert.deepEqual((await call(creator, session(other), undefined, 200, "?email=" + me)).videos, []);
await submit({ posted: "2026-12-31" }, 409);
await review(first, "paid", 409);
const { video: revised } = await submit({ views: 250000 });
assert.equal(revised.screenshot, false);
assert.equal((await all()).videos.length, 1);
await call(founder, key, undefined, 409, proof);
await review(first, "approve", 409);
const race = await Promise.all([1, 2].map(() => founder.POST(new Request("https://speaksona.com/videos", {
  headers: { ...key, origin: "https://speaksona.com", "content-type": "application/json" },
  method: "POST", body: JSON.stringify({ ...revised, action: "approve" }),
}))));
assert.deepEqual(race.map(r => r.status).sort(), [200, 409]);
const approved = (await all()).videos[0];
assert.equal(approved.status, "approved");
assert.equal((await mine()).monthCents, 35000);
assert.deepEqual((await all()).tax, []);
await review(approved, "reject", 409);
await submit({ views: 1 }, 409);
const { video: second } = await submit({ url: "https://instagram.com/reel/abc_12", platform: "instagram", views: 270000 });
const { video: third } = await submit({ url: "https://twitter.com/test/status/999", platform: "x", screenshot: jpg });
const { video: rejected } = await review(third, "reject");
assert.equal(rejected.cents, 0);
assert.equal(rejected.screenshot, false);
assert.equal(kv.has("{creator-videos}:proof:" + third.id), false);
await review(rejected, "paid", 409);
now += 3 * 3600000; // Jan 1 in Boise
assert.equal((await mine()).monthCents, 0);
await review(second, "approve", 400, { views: 300000 });
const { video: adjusted } = await review(second, "approve", 200, { views: 250000 });
assert.equal(adjusted.views, 250000);
const { video: paid } = await review(approved, "paid", 200, { views: 0, cents: 0 });
assert.equal(paid.cents, 35000);
await review(paid, "paid", 409);
assert.deepEqual((await all()).tax, []);
await review(adjusted, "paid");
assert.equal((await mine()).monthCents, 35000);
assert.equal((await mine()).totalCents, 70000);
assert.deepEqual((await all()).tax, [{ email: me, cents: 70000 }]);
now += 366 * 86400000;
assert.deepEqual((await all()).tax, []);
assert.equal((await mine()).totalCents, 70000);
offline = true;
await call(creator, session(me), undefined, 503);
await call(founder, key, undefined, 503);
console.log("PASS Creator video isolation, proof, payment, calendar and review checks");
