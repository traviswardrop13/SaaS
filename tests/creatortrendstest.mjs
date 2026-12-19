// Keep daily research off the request path. Run the real cron with the mail
// jobs stubbed and the actual trends module with a fake store and network.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import ts from "typescript";
import * as crypto from "node:crypto";

const env = { FOUNDER_KEY: "founder-key-test", CRON_SECRET: "cron-test", XAI_API_KEY: "key-for-test" };
const load = (file, deps, fetch) => {
  const source = readFileSync(new URL("../" + file, import.meta.url), "utf8");
  const { outputText } = ts.transpileModule(source, { compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022,
  } });
  const out = {};
  new Function("exports", "require", "process", "fetch", outputText)(out, (name) => {
    assert.ok(deps[name], "unexpected dependency " + name);
    return deps[name];
  }, { env }, fetch);
  return out;
};

const founder = load("lib/founder.ts", {
  "node:crypto": crypto, "next/server": { NextResponse: Response },
  "@/lib/slpAuth": {}, "@/lib/caseload": {}, "@/lib/workEmail": {},
});
let runs = 0, mail = 0, welcome = 0, configured = true;
const noop = async () => {};
const { GET } = load("app/api/cron/nurture/route.ts", {
  "next/server": { NextResponse: Response },
  "@/lib/slpWelcome": { runSlpWelcome: async () => { welcome++; } },
  "@/lib/nurture": { configured: () => configured, runDue: async () => { mail++; } },
  "@/lib/founder": founder,
  "@/lib/creatorTrends": { runCreatorTrends: async () => { runs++; } },
  "@/lib/mail": { mailConfigured: () => false }, "@/lib/report": { runReports: noop }, "@/lib/weekly": { runWeekly: noop },
  "@/lib/contacts": { backfill: noop, syncUnsubscribes: noop }, "@/lib/revenuecat": { runRc: noop },
});
const request = (headers) => GET({
  headers: new Headers(headers),
  nextUrl: new URL("https://speaksona.com/api/cron/nurture?key=" + env.FOUNDER_KEY),
});
assert.equal((await request({ authorization: "Bearer wrong" })).status, 401);
assert.equal((await request({ "x-founder-key": "wrong" })).status, 401);
assert.equal(runs, 0, "no spending with a bad key or a key in the URL");
assert.equal((await request({ authorization: "Bearer " + env.CRON_SECRET })).status, 200);
assert.equal(runs, 1, "daily cron must refresh trends");
assert.equal((await request({ "x-founder-key": env.FOUNDER_KEY })).status, 200);
assert.equal(runs, 2, "a manual refresh requires the correct header");
assert.equal(mail, 2);
assert.equal(welcome, 2, "keep the clinician welcome job");
configured = false;
assert.equal((await request({ authorization: "Bearer " + env.CRON_SECRET })).status, 500);
assert.equal(runs, 3, "a mail configuration issue should not disable research");
assert.equal(mail, 2);
assert.equal(welcome, 2);

const db = new Map();
async function kvCmd([op, key, val, ...args]) {
  if (op === "GET") return db.get(key) ?? null;
  if (op === "SET" && args.includes("NX") && db.has(key)) return null;
  if (op === "SET") { db.set(key, val); return "OK"; }
  throw new Error("unexpected command");
}
const calls = [];
const items = [
  { what: "The tiny routine", why: "Parents recognize it.", idea: "Show a Sona game after snack." },
  { what: "Guess the sound", why: "Parents can join.", idea: "Reveal the game after the sound." },
  { what: "Two choices", why: "An easy vote.", idea: "Ask which game to try." },
];
const reply = (rows) => Response.json({ status: "completed", output: [
  { type: "web_search_call", status: "completed" },
  { type: "message", content: [{ type: "output_text", text: JSON.stringify({ items: rows }) }] },
] });
let send = () => reply(items);
const trends = load("lib/creatorTrends.ts", { "@/lib/slpAuth": { kvCmd } }, async (url, init) => {
  calls.push({ url, ...init, body: JSON.parse(init.body) });
  return send();
});
const { runCreatorTrends: run, latestCreatorTrends: latest } = trends;
const today = Date.parse("2026-12-18T16:00:00Z"), tomorrow = today + 86400000;
const card = { date: "2026-12-18", items };
assert.equal(await latest(), null);
assert.equal(calls.length, 0, "viewing the hub never calls Grok");
await Promise.all([run(today), run(today)]);
assert.deepEqual(await latest(), card);
assert.equal(calls.length, 1, "overlapping cron jobs only pay once");
assert.equal(calls[0].url, "https://api.x.ai/v1/responses");
assert.equal(calls[0].method, "POST");
assert.equal(new Headers(calls[0].headers).get("authorization"), "Bearer key-for-test");
assert.equal(calls[0].body.input, "Find 3 trends from the last 48 hours in parenting, kids' speech, or education content on TikTok, Instagram and X. For each: what it is, why it's working, and one specific way a speech therapist could use it to make a short video that mentions a kids' speech practice app. No medical claims. Plain words, under 40 words each.");
assert.deepEqual(calls[0].body.tools, [{ type: "web_search" }, { type: "x_search" }]);
assert.deepEqual(Object.keys(calls[0].body).sort(), ["input", "max_turns", "model", "store", "text", "tool_choice", "tools"],
  "no user identifiers, prior conversations or attachments");
assert.equal(calls[0].body.model, "grok");
assert.equal(calls[0].body.tool_choice, "required");
assert.equal(calls[0].body.store, false);
assert.ok(calls[0].signal instanceof AbortSignal);
assert.deepEqual([...db.values()].filter(v => v === JSON.stringify(card)), [JSON.stringify(card)]);
// Simulate expiry of the short retry lock, preserving only the last good card.
function expireLock() { for (const [key, val] of db) if (val !== JSON.stringify(card)) db.delete(key); }
expireLock();
await run(today);
assert.equal(calls.length, 1, "a successful refresh is enough for that day");
delete env.XAI_API_KEY;
await run(tomorrow);
assert.deepEqual(await latest(), card);
assert.equal(calls.length, 1);
env.XAI_API_KEY = "key-for-test";
for (const bad of [
  () => { throw Error("network"); },
  () => new Response("busy", { status: 429 }),
  () => new Response("bad json"),
  () => Response.json({ status: "completed", output: [
    { type: "message", content: [{ type: "output_text", text: JSON.stringify({ items }) }] },
  ] }), // plausible ideas with no live search
  () => reply(items.slice(0, 2)),
  () => reply([...items.slice(0, 2), { ...items[2], idea: "This app diagnoses speech problems." }]),
  () => reply([...items.slice(0, 2), { ...items[2], idea: "Fix speech in seven days." }]),
  () => reply([...items.slice(0, 2), { ...items[2], idea: "Replace speech therapy with this app." }]),
  () => reply([...items.slice(0, 2), items[0]]),
  () => reply([...items.slice(0, 2), { ...items[2], idea: "more ".repeat(40) }]),
  () => reply([...items.slice(0, 2), { ...items[2], idea: "<script>unsafe</script>" }]),
]) {
  expireLock();
  send = bad;
  const count = calls.length;
  await run(tomorrow);
  assert.equal(calls.length, count + 1);
  assert.deepEqual(await latest(), card, "failed or malformed response must keep the last card intact");
}
expireLock();
let first = true;
send = () => {
  if (!first) return reply(items);
  first = false;
  return Response.json({ error: { code: "model_not_found" } }, { status: 404 });
};
await run(tomorrow);
assert.equal(calls.at(-1).body.model, "grok-4.7");
assert.equal(calls.at(-1).body.input, calls[0].body.input);
assert.deepEqual(await latest(), { ...card, date: "2026-12-19" });
console.log("PASS Creator trends • authenticated daily refresh, fixed prompt, live search, last good card");
