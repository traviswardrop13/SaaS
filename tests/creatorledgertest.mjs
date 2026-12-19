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
  if (key.startsWith("-- creator-video:delete")) {
    const [n, ledger, owner, prefix] = args;
    assert.equal(n, 3);
    for (const [id, raw] of hash(owner)) {
      const row = JSON.parse(raw);
      kv.delete(prefix + id);
      if (["approved", "paid"].includes(row.status)) {
        const { email, version, cents, status, posted, submittedAt, approvedAt, paidAt } = row;
        hash(ledger).set(id, JSON.stringify({ id, email, version: version + 1, cents, status, posted,
          submittedAt, approvedAt, paidAt, views: 0, deleted: true, screenshot: false, links: [] }));
      } else hash(ledger).delete(id);
    }
    kv.delete(owner);
    return 1;
  }
  assert.ok(key.startsWith("-- creator-video:save"));
  const [n, ledger, owner, image, links, first, approval, removed, id, previous, row, proof, action, email, bonus, joined, ...tokens] = args;
  assert.equal(n, 7);
  if (action === "submit" && (kv.get(approval) !== joined || kv.has(removed))) return -2;
  if ((hash(ledger).get(id) || "") !== previous) return 0;
  if (previous && !hash(owner).has(id) && action === "submit") return 0;
  if (tokens.some(t => hash(links).has(t) && (!previous || hash(links).get(t) !== id))) return -1;
  const isFirst = !previous && !hash(first).has(email);
  if (isFirst) hash(first).set(email, id);
  const saved = isFirst && bonus ? bonus : row;
  for (const token of tokens) hash(links).set(token, id);
  if (!proof) kv.delete(image);
  else if (proof !== "keep") kv.set(image, proof);
  hash(ledger).set(id, saved);
  if (!previous || hash(owner).has(id)) hash(owner).set(id, saved);
  return saved;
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
const { creatorPay: pay } = load("lib/creatorConfig");
const me = "approved@example.test", other = "other@example.test", pending = "waiting@example.test";
const iso = ms => new Date(ms).toISOString();
const hour = 3600000, windowMs = pay.days * 24 * hour;
const enrolled = now - (pay.bonusHours + 1) * hour;
for (const email of [me, other, pending]) {
  kv.set("slpacct:" + email, JSON.stringify({ email }));
  kv.set("slpsessfrom:" + email, "100");
  if (email !== pending) kv.set("creator:approved:" + email, iso(enrolled));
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
const link = (id, views = 0) => ({ url: "https://www.tiktok.com/@demo/video/" + id + "?s=1", platform: "TikTok", views });
const one = { links: [link(123)], posted: iso(now - hour) };
const submit = (patch, status) => call(creator, session(me), { ...one, ...patch }, status);
const review = ({ id, version }, action, status, views) => call(founder, key, { id, version, action, views }, status);
const correct = ({ id, version }, posted, status, views) =>
  call(founder, key, { id, version, action: "correctDate", posted, views }, status);
const mine = () => call(creator, session(me));
const all = () => call(founder, key);
await call(creator, {}, one, 401);
await call(creator, session(pending), one, 403);
await call(creator, session(pending), undefined, 403);
await call(creator, { ...session(me), origin: "https://elsewhere.test" }, one, 401);
await call(creator, { ...session(me), "user-agent": "SonaSLPApp/1" });
await call(founder, session(me), undefined, 401, "?key=" + env.FOUNDER_KEY);
await call(founder, { ...key, origin: "https://elsewhere.test" }, one, 403);
for (const patch of [
  { posted: iso(enrolled - 1) }, { posted: iso(now + 1) }, { posted: "2026-11-31" },
  { links: [] }, { links: [link(1), link(2)] }, { links: [null] },
  { screenshot: "data:audio/mp3;base64,AAAA" }, { screenshot: "data:image/jpeg;base64,AAAA" },
]) await submit(patch, 400);
for (const patch of [
  { views: -1 }, { views: 0.5 }, { views: "10000" }, { views: null },
  { platform: "Facebook" }, { url: "https://www.tiktok.com.evil.test/@demo/video/123" },
  { url: "javascript:alert(1)" }, { url: "https://tiktok.com/@demo" },
]) await submit({ links: [{ ...link(1), ...patch }] }, 400);
await submit({ screenshot: "z".repeat(530000) }, 413);
assert.deepEqual((await all()).videos, []);
assert.equal((await mine()).firstVideoUsed, false);
const original = read("public/slp-shot-practice.jpg");
const tagged = Buffer.concat([original.subarray(0, 2), Buffer.from([255, 254, 0, 8]), Buffer.from("secret"), original.subarray(2)]);
const jpg = "data:image/jpeg;base64," + tagged.toString("base64");
const { video: first } = await submit({ screenshot: jpg, email: other, status: "paid", cents: 1, child: "secret" });
assert.equal(first.email, me);
assert.equal(first.bonus, true); // Exactly 48 hours after joining, submitted an hour later
assert.equal(first.cents, pay.bonusCents);
assert.equal(first.status, "submitted");
assert.equal(first.links[0].url, one.links[0].url.split("?")[0]);
assert.equal(first.screenshot, true);
assert.equal((await mine()).allCents, 0);
assert.equal((await mine()).bonusEarned, false);
assert.equal((await mine()).firstVideoUsed, true);
assert.ok(!JSON.stringify(await all()).includes("secret"));
assert.ok(!JSON.stringify(await all()).includes("base64"));
const proof = "?id=" + first.id + "&version=1";
await call(founder, session(me), undefined, 401, proof);
const image = (await call(founder, key, undefined, 200, proof)).screenshot;
assert.ok(!Buffer.from(image.split(",")[1], "base64").includes("secret"));
assert.match(image, /^data:image\/jpeg;base64,\/9j/);
await call(creator, session(other), { ...one, links: [{ ...link(123), url: "https://tiktok.com/@another/video/123" }] }, 409);
await call(creator, session(other), { ...one, id: first.id, version: first.version }, 409);
assert.deepEqual((await call(creator, session(other), undefined, 200, "?email=" + me)).videos, []);
await submit({ posted: iso(now) }, 409);
await submit({ ...first, posted: iso(now), screenshot: null }, 409);
await submit({ ...first, links: [link(2)], screenshot: null }, 409);
await review(first, "paid", 409);
const { video: revised } = await submit({ id: first.id, version: first.version, links: [link(123, 500000)] });
assert.equal(revised.screenshot, false);
assert.equal(revised.cents, pay.bonusCents);
assert.equal((await all()).videos.length, 1);
await call(founder, key, undefined, 409, proof);
await review(first, "approve", 409);
const race = await Promise.all([1, 2].map(() => founder.POST(new Request("https://speaksona.com/videos", {
  headers: { ...key, origin: "https://speaksona.com", "content-type": "application/json" },
  method: "POST", body: JSON.stringify({ ...revised, action: "approve", views: [500000] }),
}))));
assert.deepEqual(race.map(r => r.status).sort(), [200, 409]);
const approved = (await all()).videos[0];
assert.equal(approved.status, "approved");
assert.equal((await mine()).monthCents, pay.bonusCents);
assert.equal((await mine()).bonusEarned, true);
await review(approved, "reject", 409);
await submit({ id: approved.id, version: approved.version, links: [link(123, 150)] }, 409);
const links = [
  link(124, 250),
  { url: "https://instagram.com/reel/abc_12", platform: "Instagram", views: 250 },
  { url: "https://youtu.be/abcdefghijk", platform: "YouTube Shorts", views: 250 },
  { url: "https://facebook.com/reel/777", platform: "Facebook", views: 249 },
];
const { video: partial } = await submit({ links: links.slice(0, 3), bonus: true });
const { video: second } = await submit({ id: partial.id, version: partial.version, links, bonus: true });
assert.equal(second.links.length, 4);
assert.equal(second.bonus, false);
assert.equal(second.views, 999);
assert.equal(second.cents, 0);
for (const [i, url] of [[1, "https://www.instagram.com/p/abc_12/"], [2, "https://youtube.com/shorts/abcdefghijk"],
  [3, "https://www.facebook.com/watch/?v=777"]]) {
  await submit({ links: [{ ...links[i], url }] }, 409);
}
const { video: third } = await submit({ links: [link(125)], screenshot: jpg });
const { video: rejected } = await review(third, "reject");
assert.equal(rejected.cents, 0);
assert.equal(rejected.screenshot, false);
assert.equal(kv.has("{creator-videos}:proof:" + third.id), false);
await review(rejected, "paid", 409);
now += 3 * hour; // Jan 1 in Boise
assert.equal((await mine()).monthCents, 0);
await review(second, "update", 400, [1, 2]);
const { video: adjusted } = await review(second, "update", 200, [250, 250, 250, 250]);
assert.equal(adjusted.cents, pay.rateCents);
const { video: checked } = await review(adjusted, "approve");
const originalRate = pay.rateCents;
pay.rateCents += 100; // New rates apply to future submissions only.
const { video: grown } = await review(checked, "update", 200, [250, 250, 250, 1250]);
pay.rateCents = originalRate;
assert.equal(grown.cents, 2 * pay.rateCents);
assert.equal((await mine()).monthCents, 2 * pay.rateCents);
// Approval records what's owed. Paying now would lock out later reports.
const earlyPayment = await call(founder, key, { id: grown.id, version: grown.version,
  action: "paid", canMarkPaid: true, bonus: true, closesAt: iso(now), cents: pay.capCents }, 409);
assert.match(earlyPayment.error, /views/i);
const ready = async v => (await all()).videos.find(row => row.id === v.id).canMarkPaid;
assert.equal(await ready(grown), false);
assert.equal(await ready(approved), true, "a flat bonus does not depend on views");
// The approved balance stays visible while a later count awaits review.
const increase = { id: grown.id, version: grown.version, links: grown.links.map((link, i) =>
  i ? link : { ...link, views: link.views + pay.viewsPerUnit }), screenshot: jpg };
const { video: proposed } = await submit(increase);
assert.equal(proposed.status, "approved");
assert.equal(proposed.cents, grown.cents);
assert.equal(proposed.views, grown.views);
assert.equal(proposed.pending.cents, grown.cents + pay.rateCents);
assert.equal(proposed.screenshot, true);
assert.equal((await mine()).monthCents, grown.cents);
await review(grown, "paid", 409);
await review(proposed, "paid", 409);
const { video: revisedCounts } = await review(proposed, "update", 200, [2250, 250, 250, 1250]);
assert.equal(revisedCounts.pending.cents, 4 * pay.rateCents);
assert.equal(revisedCounts.cents, grown.cents);
const { video: retained } = await review(revisedCounts, "reject");
assert.equal(retained.status, "approved");
assert.equal(retained.pending, undefined);
assert.equal(retained.screenshot, false);
assert.deepEqual(retained.links, grown.links);
assert.equal(retained.cents, grown.cents);
await review(retained, "paid", 409);
await correct(rejected, iso(now), 409);
const report = async (id, patch = {}) => (await call(creator, session(other), {
  links: [link(id, 500000)], posted: iso(enrolled + pay.bonusHours * hour + 1), ...patch,
})).video;
let late = await report(126);
assert.equal(late.bonus, false);
assert.equal(late.cents, pay.capCents);
// A mistaken date can move the first post in or out of the bonus. Use
// the original join time, original deadline length and original pay.
const originalPost = late.posted;
const frozen = { ...pay };
Object.assign(pay, { bonusCents: 1, days: pay.days + 1, bonusHours: 1, capCents: 1, rateCents: 1 });
const { video: eligible } = await correct(late, one.posted);
assert.equal(eligible.posted, one.posted);
assert.equal(eligible.bonus, true);
assert.equal(eligible.cents, frozen.bonusCents);
assert.equal(eligible.closesAt, iso(Date.parse(one.posted) + windowMs));
assert.equal(eligible.joinedAt, iso(enrolled));
await correct(late, originalPost, 409);
now += hour;
for (const invalid of [iso(enrolled - 1), iso(now), "2027-02-30", null]) await correct(eligible, invalid, 400);
late = (await correct(eligible, originalPost)).video;
assert.equal(late.bonus, false);
assert.equal(late.cents, frozen.capCents);
Object.assign(pay, frozen);
const start = (await submit({ links: [link(127, 2000)] })).video;
now = Date.parse(start.posted) + windowMs - 1;
const { video: lock } = await review(start, "update", 200, [3000]);
assert.equal(now + 1, Date.parse(retained.closesAt));
pay.capCents = retained.cents; // A new cap cannot shorten the old window.
await review(retained, "paid", 409);
assert.equal(await ready(retained), false);
Object.assign(pay, frozen);
now++;
assert.equal(await ready(retained), true, "payment opens exactly when view reporting closes");
const { video: paid } = await review(retained, "paid", 200, [0, 0, 0, 0]);
assert.equal(paid.cents, grown.cents);
assert.equal(await ready(paid), false);
await review(paid, "paid", 409);
await review(paid, "update", 409, [1, 1, 1, 1]);
await correct(paid, iso(now), 409);
await submit({ id: paid.id, version: paid.version, links }, 409);
await submit({ links: [link(130)] }, 400);
await review(lock, "update", 400, [3500]);
await review(lock, "approve", 400, [3001]);
const { video: locked } = await review(lock, "approve", 200, [2000]);
await review(locked, "update", 400, [3000]);
assert.equal(locked.cents, 2 * pay.rateCents);
assert.equal((await mine()).allCents, pay.bonusCents + 4 * pay.rateCents);
for (let i = 0; i < 7; i++) {
  const row = i ? await report(130 + i, { posted: iso(now) }) : late;
  const { video } = await review(row, "approve");
  assert.equal(await ready(video), true, "capped videos are payable immediately");
  await review(video, "paid");
  const cents = (i + 1) * pay.capCents;
  assert.deepEqual((await all()).tax, cents > pay.taxCents ? [{ email: other, cents }] : []);
}
now += 366 * 86400000;
assert.deepEqual((await all()).tax, []);
assert.equal((await mine()).allCents, pay.bonusCents + 4 * pay.rateCents);
const { deleteCreatorVideos, submitVideo, byCreator, firstVideoUsed } = load("lib/creatorVideos");
const { video: pendingProof } = await submit({ links: [link(888)], posted: iso(now), screenshot: jpg });
kv.set("creator:removed:" + me, "1");
await call(creator, session(me), undefined, 403);
await assert.rejects(() => submitVideo(me, iso(enrolled), { links: [link(889)], posted: iso(now) }), { status: 403 });
kv.delete("creator:approved:" + me);
assert.equal(await deleteCreatorVideos(me), true);
assert.equal(kv.has("{creator-videos}:proof:" + pendingProof.id), false);
const kept = (await all()).videos.filter(row => row.email === me);
assert.equal(kept.length, 3);
assert.ok(kept.every(row => row.deleted && !row.links.length && !row.views && !row.screenshot));
await review(approved, "paid", 409);
const owe = kept.find(row => row.id === approved.id);
assert.equal(owe.canMarkPaid, true, "deleted accounts can still be paid without view data");
await review(owe, "update", 409, []);
await correct(owe, owe.posted, 409);
assert.equal((await review(owe, "paid")).video.cents, pay.bonusCents);
assert.equal(kv.has(byCreator(me)) && hash(byCreator(me)).size > 0, false);
// Rejoining with the same email starts with an empty list, but the original
// first-video claim still applies even if the approval clock starts again.
kv.delete("creator:removed:" + me);
kv.set("creator:approved:" + me, iso(now));
assert.equal(await firstVideoUsed(me), true);
const returned = await mine();
assert.deepEqual(returned.videos, []);
assert.equal(returned.firstVideoUsed, true);
assert.equal(returned.bonusEarned, false);
const { video: again } = await submit({ links: [link(892, pay.viewsPerUnit)], posted: iso(now) });
assert.equal(again.bonus, false);
assert.equal(again.cents, pay.rateCents);
// Concurrent valid first posts can claim only one bonus.
kv.set("creator:approved:" + pending, iso(now));
const pair = await Promise.all([890, 891].map(id => call(creator, session(pending), { links: [link(id)], posted: iso(now) })));
assert.equal(pair.filter(r => r.video.bonus).length, 1);
const bonus = (await review(pair.find(r => r.video.bonus).video, "approve")).video;
assert.equal((await review(bonus, "paid")).video.cents, pay.bonusCents);
// Backdating to a shorter window cannot automatically approve late views.
// Correcting another post to the same date cannot create a second bonus.
const originalJoin = iso(now);
now += hour;
const { video: early } = await submit({ links: [link(893, pay.viewsPerUnit)], posted: iso(now) });
const { video: owed } = await review(early, "approve");
const { video: moved } = await correct(owed, originalJoin);
assert.equal(moved.bonus, false);
assert.equal(moved.cents, pay.rateCents);
const { video: restored } = await correct(moved, early.posted);
now = Date.parse(moved.closesAt);
const more = { posted: early.posted, id: early.id, links: [link(893, 3 * pay.viewsPerUnit)] };
const { video: added } = await submit({ ...more, version: restored.version });
assert.equal(added.pending.reportedAt, iso(now));
await correct(added, originalJoin, 400, [1]);
now = Date.parse(early.closesAt);
assert.equal(await ready(added), false, "pending updates block payment even after counting closes");
await review(added, "paid", 409);
await submit({ ...more, version: added.version }, 400);
await review(added, "approve", 400, [added.pending.views + 1]);
const { video: earned } = await review(added, "approve");
assert.equal(earned.pending, undefined);
assert.equal(earned.cents, 3 * pay.rateCents);
assert.equal(earned.approvedAt, owed.approvedAt);
assert.equal((await mine()).allCents, earned.cents);
await correct(earned, originalJoin, 400);
await correct(earned, originalJoin, 400, [earned.views + 1]);
const { video: verified } = await correct(earned, originalJoin, 200, [pay.viewsPerUnit]);
assert.equal(verified.cents, pay.rateCents);
assert.equal(verified.closesAt, moved.closesAt);
await submit({ ...more, posted: originalJoin, version: verified.version }, 400);
offline = true;
await assert.rejects(() => firstVideoUsed(me), { status: 503 });
await call(creator, session(me), undefined, 503);
await call(founder, key, undefined, 503);
console.log("PASS Creator video isolation, proof, first post, pooled views, payment, calendar and review checks");
