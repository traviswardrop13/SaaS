// The therapist mailing list used to receive a holiday checkout campaign.
// Exercise the email now delivered instead, with the transport stubbed out.
import { existsSync, readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import path from "node:path";

const require = createRequire(import.meta.url);
const ts = require("typescript");
const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const read = (file) => readFileSync(path.join(REPO, file), "utf8");
let fails = 0;
function ok(name, result) {
  if (!result) fails++;
  console.log((result ? "PASS " : "FAIL ") + name);
}

const sent = [];
const stubs = {
  "@/lib/mail": { mailConfigured: () => true, sendMail: async (message) => { sent.push(message); return { ok: true }; } },
  "@/lib/launch": { APP_READY: true },
  "@/lib/site": { APP_HOST: "app.speaksona.com" },
};
const auth = {};
const js = ts.transpileModule(read("lib/slpAuth.ts"), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true },
}).outputText;
new Function("require", "exports", js)((s) => stubs[s] || require(s), auth);
const email = "slp@example.com";
const link = "https://app.speaksona.com/api/slp/auth/verify?token=test-only";
const free = "Free for you and every family you work with.";
const sale = /Sona Pro|Sona Clinic|trial|checkout|\/plans|\$\d|% off|upgrade/i;
for (const [label, opts] of [
  ["sign-up", { signup: true }],
  ["app sign-up", { signup: true, code: "123456" }],
  ["returning sign-in", {}],
  ["legacy subscription", { started: { name: "Sona Pro", trial: false } }],
  ["legacy trial", { started: { name: "Sona Pro", trial: true } }],
]) {
  const result = await auth.sendMagicEmail(email, link, "Sam & Alex", opts);
  const m = sent.pop();
  ok(label + " keeps a working sign-in link in both parts", result.sent && m.to === email &&
    m.html.includes('href="' + link + '"') && m.text.includes(link) && m.html.includes("Sam &amp; Alex"));
  ok(label + " explains free access without a sales pitch",
    m.text.includes(free) && m.html.includes(free) && !sale.test(m.subject + m.text + m.html));
  ok(label + " keeps the sign-in subject or the app code",
    opts.code ? m.subject.includes("123 456") && m.html.includes("123 456") && m.text.includes("123 456") : m.subject === "Your Sona sign-in link");
  ok(label + " gives a billing reminder only for an existing subscription",
    [m.html, m.text].every((s) => s.includes("Any existing subscription continues until canceled.") === Boolean(opts.started)));
}

for (const [label, send] of [
  ["family invite", () => auth.sendParentInviteEmail(email, "https://app.speaksona.com/join.html", "Sam", true)],
  ["family login", () => auth.sendFamilyLoginEmail(email, { user: "example", password: "test-only", link: "https://app.speaksona.com/join.html" }, "Sam", true)],
]) {
  await send();
  const m = sent.pop();
  ok(label + " explains full coverage without selling a limited version", [m.text, m.html].every((s) =>
    s.includes("Sona Premium is free for your family through your speech therapist.") && !/free version/.test(s) && !sale.test(s)));
}

ok("a verified clinician goes directly to the dashboard", !/start=trial|checkout/.test(read("app/api/slp/auth/verify/route.ts")));
ok("opt-in and scheduled jobs cannot send the old sales campaign", !/sendBfEmail|runBfDaily|lib\/bfmail/.test(
  read("app/api/lead/route.ts") + read("app/api/cron/nurture/route.ts")));
ok("the manual campaign is retired", !existsSync(path.join(REPO, "app/api/founders/bf-send/route.ts")) &&
  !/bf-send|id="bfSend"/.test(read("public/leads.html")));
console.log(fails ? fails + " FAILED" : "ALL PASS");
process.exit(fails ? 1 : 0);
