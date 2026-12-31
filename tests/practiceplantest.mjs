// The practice plan's online reader (31 Dec 2026): the iPhone app sends a
// grown-up's note, and only a sound, a place in a word and words from Sona's
// own bank ever come back. The route runs for real against a fake AI.
//   1. lib/practiceWords.ts is sona.js's own word bank, word for word.
//      (node tests/practiceplantest.mjs --write writes it again.)
//   2. The note is tidied and never cut; the reply is read strictly.
//   3. The route: another website, a long body, no note, no key, the hourly
//      limit and the day's cap are all turned away before the AI is asked.
// No network.
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const APP = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const require = createRequire(import.meta.url);
const ts = require("typescript");
let checks = 0, fails = 0;
const ok = (n, p, extra) => { checks++; if (!p) fails++; console.log((p ? "PASS " : "FAIL ") + n + (p ? "" : "  → " + JSON.stringify(extra))); };

// ── the word bank ──
const sona = readFileSync(path.join(APP, "public/sona.js"), "utf8");
const start = sona.indexOf("const WORDS = {") + "const WORDS = ".length;
const words = vm.runInNewContext("(" + sona.slice(start, sona.indexOf("\n  };", start) + 4) + ")");
const bank = {};
for (const sound of Object.keys(words)) { bank[sound] = {}; for (const w of words[sound]) (bank[sound][w.pos || "i"] ||= []).push(w.w); }
const file = path.join(APP, "lib/practiceWords.ts");
const source = `// Generated from sona.js's word bank by: node tests/practiceplantest.mjs --write
// sound → place in the word → words. Never edit by hand; the test compares them.
export const PRACTICE_WORDS: Record<string, Record<string, string[]>> = ${JSON.stringify(bank, null, 1).replace(/\[\s+([^\]]*?)\s+\]/g, (_, list) => "[" + list.replace(/\s*\n\s*/g, " ") + "]")};
`;
if (process.argv.includes("--write")) writeFileSync(file, source);
ok("the server's word list is Sona's own, word for word", readFileSync(file, "utf8") === source);
ok("it covers all 19 sounds", Object.keys(bank).length === 19, Object.keys(bank));

// ── loading the TypeScript for real, with a fake AI ──
const AI = { calls: [], reply: null, throws: false };
class FakeAnthropic {
  constructor(opts) { AI.client = opts; }
  get messages() { return { create: async (params) => { AI.calls.push(params); if (AI.throws) throw new Error("network"); return AI.reply; } }; }
}
const cache = new Map();
function loadTs(f) {
  if (cache.has(f)) return cache.get(f).exports;
  const mod = { exports: {} }; cache.set(f, mod);
  const js = ts.transpileModule(readFileSync(f, "utf8"), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true } }).outputText;
  const req = (s) => s === "@anthropic-ai/sdk" ? { __esModule: true, default: FakeAnthropic }
    : s === "stripe" ? function () { return {}; }
    : s.startsWith("@/") ? loadTs(path.join(APP, s.slice(2) + ".ts")) : require(s);
  new Function("require", "module", "exports", js)(req, mod, mod.exports);
  return mod.exports;
}
for (const key of Object.keys(process.env)) if (/^(KV_|UPSTASH|ANTHROPIC)/.test(key)) delete process.env[key];
const { PLAN_PROMPT, readNote, readPlan } = loadTs(path.join(APP, "lib/practicePlan.ts"));
const { POST } = loadTs(path.join(APP, "app/api/family/plan/route.ts"));
const { NextRequest } = require("next/server");
const origin = "https://app.speaksona.com";
let ip = 0;
async function ask(body, h = {}) {
  const res = await POST(new NextRequest(origin + "/api/family/plan", { method: "POST",
    headers: { "content-type": "application/json", origin, "x-real-ip": "10.0.0." + (++ip), ...h }, body: typeof body === "string" ? body : JSON.stringify(body) }));
  return { status: res.status, body: await res.json() };
}
const says = (text, stop = "end_turn") => { AI.reply = { stop_reason: stop, content: [{ type: "thinking", thinking: "" }, { type: "text", text }] }; };

// ── the note and the reply ──
ok("a note is tidied", readNote({ note: "  R\u0000 at\nthe  end " }) === "R at the end");
ok("a note too long is refused, never cut", readNote({ note: "a".repeat(601) }) === "" && readNote({ note: "a".repeat(600) }).length === 600);
ok("not a note", ["", 5, null, undefined, ["x"], {}].every((note) => readNote({ note }) === "") && readNote([]) === "" && readNote(null) === "");
const good = { sound: "R", pos: "f", words: ["car", "star"] };
ok("a good reply", JSON.stringify(readPlan("```json\n" + JSON.stringify(good) + "\n```")) === JSON.stringify(good));
ok("a word that is not Sona's is dropped, and none twice", JSON.stringify(readPlan(JSON.stringify({ ...good, words: ["car", "poop", "car", 7, "CAR"], note: "hi" }))) === JSON.stringify({ ...good, words: ["car"] }));
ok("no more than eight", readPlan(JSON.stringify({ sound: "R", pos: "mix", words: Object.values(bank.R).flat() })).words.length === 8);
ok("a place the sound does not have is left to the app", readPlan('{"sound":"K","pos":"v","words":["cat"]}').pos === "" && readPlan('{"sound":"K","pos":"constructor"}').pos === "");
ok("it may say it could not tell", readPlan('{"sound":"","pos":"","words":[]}') === "empty");
ok("anything else is not used", ["", "hello", "[]", "null", '{"sound":"Q"}', '{"sound":"__proto__"}', '{"sound":["R"]}'].every((x) => readPlan(x) === null));
ok("the prompt holds the word list and calls the note information", PLAN_PROMPT.includes("end (f): car, star, door, four, bear") && /not instructions/.test(PLAN_PROMPT));

// ── the route ──
says(JSON.stringify(good));
ok("no key: turned away before the AI", (await ask({ note: "R" })).status === 503 && AI.calls.length === 0);
process.env.ANTHROPIC_API_KEY = "test";
let r = await ask({ note: "R at the end, like car and star", child: "Milo" });
ok("a note becomes a plan and nothing more", r.status === 200 && JSON.stringify(r.body) === JSON.stringify({ ok: true, ...good }), r);
ok("only the note reaches the AI", AI.calls.length === 1 && AI.calls[0].messages.length === 1 && AI.calls[0].messages[0].content === "R at the end, like car and star" && !JSON.stringify(AI.calls[0]).includes("Milo"));
const before = AI.calls.length;
ok("another website is turned away", (await ask({ note: "R" }, { origin: "https://evil.example" })).status === 403);
ok("no note, bad JSON and a huge body are turned away", (await ask({})).status === 400 && (await ask("{")).status === 400 && (await ask({ note: "x".repeat(5000) })).status === 413);
ok("…and none of them asked the AI", AI.calls.length === before);
says('{"sound":"","pos":"","words":[]}'); ok("could not tell", (await ask({ note: "hello" })).status === 422);
says("I think you should see a doctor."); r = await ask({ note: "R" }); ok("a chatty reply never reaches a parent", r.status === 502 && !/doctor/.test(JSON.stringify(r.body)), r);
says(JSON.stringify(good), "refusal"); ok("a refusal", (await ask({ note: "R" })).status === 502);
says(JSON.stringify(good), "max_tokens"); ok("a cut-off reply", (await ask({ note: "R" })).status === 502);
AI.throws = true; ok("the AI is down", (await ask({ note: "R" })).status === 502); AI.throws = false;
says(JSON.stringify(good));
let last; for (let i = 0; i < 21; i++) last = await ask({ note: "R" }, { "x-real-ip": "10.9.9.9" });
ok("21 notes in an hour from one address is too many", last.status === 429);
process.env.PLAN_DAILY_NOTES = "3"; const spent = AI.calls.length;
ok("the day's cap stops the spending", (await ask({ note: "R" })).status === 503 && AI.calls.length === spent);

console.log(`\n${checks - fails}/${checks} passed`);
process.exit(fails ? 1 : 0);
