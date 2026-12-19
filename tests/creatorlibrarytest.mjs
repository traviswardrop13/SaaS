// Exercise the real Creator Hub route, approval check and editable copy.
// Only signed session lookup, time, trends and the store are simulated.
import assert from "node:assert/strict";
import { readFileSync, existsSync } from "node:fs";
import ts from "typescript";

const origin = "https://app.speaksona.com";
const first = "one@clinic.example", second = "two@clinic.example";
const grants = new Set([first]), steps = new Map();
let now = Date.parse("2026-12-21T06:59:59.999Z"); // Sunday night in Boise
class Clock extends Date {
  constructor(...args) { super(...(args.length ? args : [now])); }
  static now() { return now; }
}
let revoked = false, storeDown = false, reads = 0, trends = null;
const auth = {
  readSession(req) {
    const email = req.headers.get("cookie");
    return email && { email, iat: 100, exp: now + 1000 };
  },
  liveSession(session) { return revoked ? null : session; },
  kvCmd([cmd, key, ...fields]) {
    if (cmd === "MGET") {
      const email = key.slice("slpsessfrom:".length);
      assert.deepEqual(fields, ["slpacct:" + email, "creator:approved:" + email]);
      return ["1", "{}", grants.has(email) ? "1" : null];
    }
    if (storeDown) return undefined;
    const row = steps.get(key) || new Map();
    if (cmd === "HMGET") return fields.map(f => row.get(f) ?? null);
    assert.equal(cmd, "HSET");
    const [field, value] = fields, created = !row.has(field);
    row.set(field, value);
    steps.set(key, row);
    return Number(created);
  },
};
function load(file, deps = {}) {
  const path = new URL("../" + file + ".ts", import.meta.url);
  assert.ok(existsSync(path), file + " must exist");
  const source = readFileSync(path, "utf8");
  const { outputText } = ts.transpileModule(source, { compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022,
  } });
  const out = {};
  new Function("exports", "require", "Date", "fetch", outputText)(out, name => {
    assert.ok(deps[name], "unexpected dependency " + name);
    return deps[name];
  }, Clock, () => assert.fail("reading the hub must not make network calls"));
  return out;
}
const core = { "@/lib/slpAuth": auth, "@/lib/origin": load("lib/origin") };
const { GET, POST } = load("app/api/slp/creator/route", {
  ...core,
  "@/lib/creatorAccess": load("lib/creatorAccess", { ...core, "@/lib/slpApp": load("lib/slpApp") }),
  "@/lib/creatorContent": load("lib/creatorContent"),
  "@/lib/creatorVideos": load("lib/creatorVideos", core),
  "@/lib/creatorTrends": { latestCreatorTrends: () => { reads++; return trends; } },
});

async function call(email, status, data, extra = {}) {
  const headers = { origin, "content-type": "application/json", ...extra };
  if (email) headers.cookie = email;
  const write = data !== undefined;
  const req = new Request(origin + "/api/slp/creator?approved=1&email=" + second, {
    method: write ? "POST" : "GET", headers, body: write ? JSON.stringify(data) : undefined,
  });
  const res = await (write ? POST : GET)(req);
  assert.equal(res.status, status);
  assert.match(res.headers.get("cache-control"), /private.*no-store/);
  const result = await res.json();
  assert.equal(result.ok, status === 200);
  if (write || !res.ok) assert.deepEqual(Object.keys(result).filter(k => k !== "error"), ["ok"]);
  return result;
}
const tick = { step: 0, checked: true, email: second };
for (const data of [undefined, tick]) {
  await call(null, 401, data);
  await call(second, 403, data);
  await call(first, 401, data, { "user-agent": "SonaSLPApp/1" });
  await call(first, 401, data, { origin: "https://other.example" });
  revoked = true;
  await call(first, 401, data);
  revoked = false;
}
assert.equal(reads, 0);
assert.equal(steps.size, 0);

const hub = await call(first, 200);
assert.equal(hub.trends, null);
assert.equal(hub.hooks.length, 100);
assert.equal(new Set(hub.hooks.map(h => h.text.trim().toLowerCase())).size, 100);
assert.deepEqual(new Set(hub.hooks.map(h => h.type)), new Set([
  "Parent tips", "Is this normal?", "Speech myths", "Behind the scenes", "Show the app", "Funny/relatable",
]));
for (const { text } of hub.hooks) {
  assert.ok(text.trim());
  assert.doesNotMatch(text, /\b(diagnos\w*|guaranteed|cures?|fixes|in \d+ days)\b/i);
}
assert.equal(hub.formats.length, 6);
assert.equal(new Set(hub.formats.map(f => f.title)).size, 6);
for (const { title, what, script, show, example } of hub.formats) {
  assert.ok(title && what && example !== script);
  assert.match(show, /#ad\b/);
  for (const spoken of [script, example]) {
    assert.match(spoken, /paid ad for Sona Speech/i);
    assert.ok(spoken.endsWith("Search Sona Speech in the App Store."));
  }
}
const age = hub.formats.find(f => /normal/i.test(f.title));
for (const years of [3, 4, 5, 6]) assert.ok(age.show.includes(String(years)));
assert.equal(hub.prompts.length, 5);
assert.equal(new Set(hub.prompts).size, 5);
assert.deepEqual(hub.checks, [false, false, false, false]);
assert.equal(steps.size, 0, "reading does not change progress");

for (const bad of [null, {}, { step: 4, checked: true }, { step: "0", checked: true },
  { step: -1, checked: true }, { step: 1, checked: 1 }]) await call(first, 400, bad);
await call(first, 400, tick, { origin: "" });
await call(first, 400, tick, { "content-type": "text/plain" });
await call(first, 400, tick, { "content-length": "513" });
assert.equal(steps.size, 0);

await Promise.all([0, 1, 2, 3].map(step => call(first, 200, { ...tick, step })));
assert.deepEqual([...steps.keys()], ["creator:steps:" + first], "ignore email in URL and body");
assert.deepEqual((await call(first, 200)).checks, [true, true, true, true]);
grants.add(second);
assert.deepEqual((await call(second, 200)).checks, [false, false, false, false]);
grants.delete(first);
await call(first, 403);
await call(first, 403, { step: 2, checked: false });
grants.add(first);
now++; // Monday midnight in Boise
trends = { date: "2026-12-20", items: [] };
const monday = await call(first, 200);
assert.deepEqual(monday.trends, trends);
assert.deepEqual(monday.checks, [true, true, true, false], "only the weekly goal resets");
await call(first, 200, { step: 1, checked: false });
await call(first, 200, { step: 3, checked: true });
assert.deepEqual((await call(first, 200)).checks, [true, false, true, true]);
storeDown = true;
await call(first, 503);
await call(first, 503, tick);
console.log("PASS Creator library, disclosures, gated checklists and Boise weekly reset");
