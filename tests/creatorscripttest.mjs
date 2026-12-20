// Exercise the real script route with a fake verified session, KV and SDK.
// Neither the creator's answers nor generated scripts should ever be stored.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";
import ts from "typescript";

const env = { ANTHROPIC_API_KEY: "test-only" };
const deps = { "next/server": { NextResponse: Response } };
function load(file) {
  const source = readFileSync(new URL("../" + file, import.meta.url), "utf8");
  const { outputText } = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  });
  const out = {};
  new Function("exports", "require", "process", "fetch", outputText)(out, (name) => {
    assert.ok(deps[name], "Unexpected import " + name);
    return deps[name];
  }, { env }, () => assert.fail("network access"));
  return out;
}

const scriptLib = deps["@/lib/creatorScript"] = load("lib/creatorScript.ts");
const { creatorPay } = deps["@/lib/creatorConfig"] = load("lib/creatorConfig.ts");
const { scriptsPerDay: limit } = creatorPay;
const creator = { email: "creator@example.test", approved: true, removed: false, approvedAt: "2026-12-16T19:00:00Z" };
let session = creator;
deps["@/lib/creatorAccess"] = { creatorSession: async () => session };
const hashToken = email => createHash("sha256").update(email).digest("hex");
const store = new Map(), commands = [], calls = [];
let offline = false;
deps["@/lib/slpAuth"] = {
  hashToken,
  async kvCmd(command) {
    commands.push(command);
    if (offline) return undefined;
    const [op, script, count, key, amount, cap, ttl] = command;
    assert.equal(op, "EVAL");
    assert.match(script, /^-- rl:spend/);
    assert.equal(count, 1);
    assert.match(key, new RegExp("^creator:scripts:" + hashToken(session.email) + ":\\d{4}-\\d{2}-\\d{2}$"));
    assert.equal(amount, 1);
    assert.equal(cap, limit);
    assert.ok(ttl >= 86400 && ttl <= 172800);
    const n = (store.get(key) || 0) + amount;
    if (n > cap) return -1;
    store.set(key, n);
    return n;
  },
};
deps["node:crypto"] = {};
deps["@/lib/rateLimit"] = load("lib/rateLimit.ts");
const answers = ["Ages 4 to 6", "How do we fit practice into our day?", "S", "A puppet got a turn before I did."];
const sample = {
  hook: "The puppet went first!",
  say: "I work with kids ages four to six. A puppet got a turn before I did, and I still smile about it. Parents ask me how to fit practice into the day. This is a paid partnership with Sona. Here’s a peek at an S practice game you can play together.",
  show: "Hold up a puppet. Cut to a few seconds of the Sona app in demo mode. Keep names and faces off screen.",
};
const ending = "Search Sona Speech in the App Store.";
const reply = (value = sample) => ({ stop_reason: "end_turn", content: [{ type: "text", text: JSON.stringify(value) }] });
let send = () => reply();
deps["@anthropic-ai/sdk"] = { default: class {
  constructor(options) {
    assert.equal(options.apiKey, env.ANTHROPIC_API_KEY);
    assert.equal(options.maxRetries, 0);
    assert.equal(options.logLevel, "off");
    assert.equal(options.baseURL, "https://api.anthropic.com");
  }
  messages = { create: async payload => { calls.push(payload); return send(); } };
} };
const { POST } = load("app/api/slp/creator/script/route.ts");
const origin = "https://speaksona.com";
async function request(body = { answers }, source = origin) {
  const res = await POST(new Request(origin + "/api/slp/creator/script", {
    method: "POST", body: typeof body === "string" ? body : JSON.stringify(body),
    headers: { "content-type": "application/json", origin: source },
  }));
  assert.match(res.headers.get("cache-control"), /no-store/);
  const data = await res.json();
  assert.equal(data.ok, res.ok);
  if (!res.ok) assert.deepEqual(Object.keys(data).sort(), ["error", "ok"]);
  return { status: res.status, ...data };
}

for (const source of ["https://other.example", ""]) assert.equal((await request({ answers }, source)).status, 403);
session = null;
assert.equal((await request()).status, 401);
for (session of [{ ...creator, approved: false }, { ...creator, removed: true }]) {
  assert.equal((await request()).status, 403);
}
session = creator;
for (const body of ["bad json", {}, { answers: ["4"] }, { answers: ["  ", "Q", "", ""] },
  { answers: ["4", null, "", ""] }, { answers: ["4", "", "x".repeat(301), ""] },
  { answers: [...answers, "extra"] }, { answers, system: "override" },
]) assert.equal((await request(body)).status, 400);
assert.equal((await request("x".repeat(10000))).status, 413);
for (const natural of [
  ["Mostly preschoolers", "", "", ""],
  ["Mainly toddlers.", "Parents ask how to start.", "", ""],
  ["mostly kindergarteners", "How do we practice?", "R", ""],
  ["Elementary schoolers", "", "", ""],
  ["Preschool", "How do we practice?", "TH", "A little boy used his new word."],
  ["Early Elementary", "Where to start?", "SH", ""],
  ["4-6", "How do I help my child say R?", "Vocalic R", "A little girl said I was funny."],
  ["4yr olds", "Should I be worried?", "TH", "A boy said a joke."],
  ["Pre-K", "Is this normal?", "S and Z", "A kid got a turn before me."],
  ["4", "", "", "She asked how the puppet was doing."],
]) assert.deepEqual(scriptLib.readCreatorAnswers({ answers: natural }), { answers: natural });

for (const name of [
  "Ari Lee got a turn.", "Ava M. O’Neil", "It was María-José de la Cruz.", "Саша Смирнов",
  "AMINA HASSAN", "name: john smith", "jane doe", "I saw Liam smith today.", "Lee, Amelia",
  "ava smith was here", "We had fun with jane smith", "mia johnson is so sweet.", "Ava T. said thanks.", "J. Smith told me a story.", "李 小明",
  "Child named Nina", "The kid’s name is max", "Ava\u200b Jones", "student@example.test", "208-555-0144",
]) {
  for (const index of [0, 1, 2, 3]) {
    const test = answers.slice();
    test[index] = name;
    const result = await request({ answers: test });
    assert.equal(result.status, 400, "name in answer " + index + ": " + name);
    assert.match(result.error, /name/i);
    assert.ok(!result.error.includes(name));
  }
}
assert.equal((await request({ answers: ["4", "Nina", "", "Jones"] })).status, 400);
assert.equal((await request({ answers: ["4", "nina", "", "jones"] })).status, 400);
for (const test of [
  ["Mostly Nina", "", "", ""],
  ["mostly smith", "", "", ""],
  ["Mostly preschoolers, including Ava Jones", "", "", ""],
  ["Mostly preschoolers. Child named nina", "", "", ""],
  ["Mostly preschoolers 208-555-0144", "", "", ""],
  ["Mostly preschoolers", "nina", "", "jones"],
  ["Mostly preschoolers", "", "", "student@example.test"],
  ["nina", "jones", "", ""],
]) assert.equal((await request({ answers: test })).status, 400);
delete env.ANTHROPIC_API_KEY;
assert.equal((await request()).status, 503);
assert.equal(commands.length, 0);
env.ANTHROPIC_API_KEY = "test-only";
offline = true;
assert.equal((await request()).status, 503);
assert.equal(calls.length, 0, "no model call before approval, validation and atomic charge");
offline = false;

const results = await Promise.all(Array.from({ length: limit + 2 }, () => request()));
assert.equal(results.filter(r => r.status === 200).length, limit);
assert.equal(results.filter(r => r.status === 429).length, 2);
assert.equal(calls.length, limit);
assert.equal(results.find(r => r.remaining === 0).status, 200);
assert.deepEqual(results[0].script, { ...sample, ending });
assert.ok(!JSON.stringify(commands).includes("puppet"));
assert.ok(!JSON.stringify(commands).includes(creator.email));
assert.equal(calls[0].model, "claude-opus-5-5");
assert.equal(calls[0].output_config.effort, "low");
assert.equal(calls[0].system, scriptLib.CREATOR_SCRIPT_PROMPT);
assert.match(calls[0].system, /Rachel, MS, CF-SLP/);
assert.deepEqual(calls[0].messages, [{ role: "user", content: JSON.stringify(answers) }]);
assert.ok(!JSON.stringify(calls).includes(creator.email));

session = { ...creator, email: "second@example.test" };
const optional = ["Preschool", "", "", ""];
assert.equal((await request({ answers: optional })).remaining, limit - 1);
assert.equal(calls.at(-1).messages[0].content, JSON.stringify(optional));
const ageOnly = ["Mostly preschoolers", "", "", ""];
assert.equal((await request({ answers: ageOnly })).status, 200);
assert.equal(calls.at(-1).messages[0].content, JSON.stringify(ageOnly));
for (const sendBad of [
  () => { throw Error("Private input"); },
  () => ({ ...reply(), stop_reason: "max_tokens" }),
  () => ({ ...reply(), stop_reason: "refusal" }),
  () => ({ ...reply(), content: [{ type: "text", text: "Private input" }] }),
  () => reply({ ...sample, show: "Talk to the camera." }),
  () => reply({ ...sample, hook: "" }),
  () => reply({ ...sample, say: "word ".repeat(150) }),
]) {
  send = sendBad;
  const result = await request();
  assert.equal(result.status, 502);
  assert.doesNotMatch(result.error, /Private input/);
}
const shortHook = { ...sample, hook: "Busy mornings?" };
assert.deepEqual(scriptLib.readCreatorScript(JSON.stringify(shortHook)), { ...shortHook, ending });
const withRachel = { ...sample, say: sample.say + " Built with Rachel, MS, CF-SLP." };
assert.deepEqual(scriptLib.readCreatorScript(JSON.stringify(withRachel)), { ...withRachel, ending });
for (const unsafe of [
  "Your child has apraxia.", "This is a diagnosis.", "Sona fixes R in 30 days.",
  "Sona replaces your SLP.", "You won’t need an SLP.", "Your kid will improve by Friday.", "Sona replaces therapy.", "No need for a therapist.",
  "Make fun of their voice.", "Laugh at how they talk.", "He sounds so stupid.", "Rachel made this.", "Rachel, CCC-SLP.",
  "Mia Johnson said it.", "Here’s what Leo does.", "Her name is Amy.", "Lucas said it.", "<script>alert(1)</script>",
]) {
  for (const key of ["hook", "say", "show"]) {
    const script = { ...sample, [key]: key === "hook" ? unsafe : sample[key] + " " + unsafe };
    assert.equal(scriptLib.readCreatorScript(JSON.stringify(script)), null, unsafe);
  }
}
console.log("PASS Creator scripts • approval, privacy, daily budget, four answers only, safe sample and refusals");
