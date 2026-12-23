// CONTACTS1: the email list is Resend's contacts (Travis, 16 Oct 2026: "I am
// done using Kit. I'm going to be using Resend", and "every new email goes
// into like a resend contact list"). Played against a fake Resend, a fake
// Kit and an in-memory store: every grown-up's email lands in the right
// segment, nobody is ever re-subscribed, unsubscribes travel both ways,
// Kit's leavers are copied before any older address is added, and nothing
// about a child reaches Resend.
import { readFileSync, existsSync } from "node:fs";
import { createHash } from "node:crypto";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import path from "node:path";

const require = createRequire(import.meta.url);
const ts = require("typescript");
const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
let fails = 0, passes = 0;
const ok = (name, cond, info) => {
  if (cond) { passes++; console.log("PASS " + name); }
  else { fails++; console.log("FAIL " + name + (info === undefined ? "" : "  → " + JSON.stringify(info))); }
};
const read = (f) => readFileSync(path.join(REPO, f), "utf8");

// ── the store: the commands lib/contacts and lib/report use ──
function store() {
  const kv = new Map(), sets = new Map(), hashes = new Map();
  const set = (k) => { if (!sets.has(k)) sets.set(k, new Set()); return sets.get(k); };
  const db = {
    kv, sets, hashes, down: false, log: [],
    cmd: async (c) => {
      db.log.push(c);
      if (db.down) return undefined;
      const [op, k, ...a] = c;
      if (op === "GET") return kv.has(k) ? kv.get(k) : null;
      if (op === "SET") { if (a.includes("NX") && kv.has(k)) return null; kv.set(k, String(a[0])); return "OK"; }
      if (op === "DEL") { const had = kv.delete(k) || hashes.delete(k) || sets.delete(k); return had ? 1 : 0; }
      if (op === "SISMEMBER") return set(k).has(String(a[0])) ? 1 : 0;
      if (op === "SADD") { let n = 0; for (const v of a) if (!set(k).has(String(v))) { set(k).add(String(v)); n++; } return n; }
      if (op === "SREM") { let n = 0; for (const v of a) if (set(k).delete(String(v))) n++; return n; }
      if (op === "SMEMBERS") return [...set(k)];
      if (op === "HGETALL") { const h = hashes.get(k) || {}; return Object.entries(h).flat(); }
      if (op === "SCARD") return set(k).size;
      // the one script lib/contacts runs: HDEL a field only if it still holds the value read
      if (op === "EVAL") { const [, key, field, val] = a; const h = hashes.get(key) || {}; if (h[field] === val) { delete h[field]; return 1; } return 0; }
      if (op === "HGET") { const h = hashes.get(k) || {}; return a[0] in h ? h[a[0]] : null; }
      if (op === "HDEL") { const h = hashes.get(k) || {}; let n = 0; for (const f of a) if (f in h) { delete h[f]; n++; } return n; }
      if (op === "HSET") { const h = hashes.get(k) || {}; for (let i = 0; i + 1 < a.length; i += 2) h[a[i]] = String(a[i + 1]); hashes.set(k, h); return 1; }
      throw new Error("unexpected " + op);
    },
  };
  return db;
}

// ── a fake Resend: contacts, segments and properties ──
function fakeResend() {
  const R = {
    contacts: new Map(), segments: [], props: [], calls: [], next: 1,
    exists: 409,          // the status Resend answers when the address is already a contact
    fail: new Map(),      // "METHOD /path-prefix" → status to answer once
    refuse: new Set(),    // addresses Resend will never take (422 on create)
    down: new Set(),      // addresses whose create always meets a 503
    key: "re_full",
  };
  const res = (status, obj) => new Response(obj === undefined ? "" : JSON.stringify(obj), { status, headers: { "Content-Type": "application/json" } });
  R.fetch = async (url, init = {}) => {
    const u = new URL(String(url)), method = init.method || "GET", body = init.body ? JSON.parse(init.body) : undefined;
    if (u.host !== "api.resend.com") throw new Error("not Resend: " + url);
    R.calls.push({ method, path: u.pathname, query: u.search, body, auth: init.headers && init.headers.Authorization });
    for (const [k, st] of R.fail) {
      const [m, p] = k.split(" ");
      if (m === method && u.pathname.startsWith(p)) { R.fail.delete(k); return res(st, { message: "planned " + st }); }
    }
    if ((init.headers && init.headers.Authorization) !== "Bearer " + R.key) return res(401, { name: "restricted_api_key", message: "This API key is restricted to only send emails" });
    const page = (rows) => {
      const limit = Number(u.searchParams.get("limit") || 20), after = u.searchParams.get("after");
      const from = after ? rows.findIndex((r) => r.id === after) + 1 : 0;
      const data = rows.slice(from, from + limit);
      return res(200, { object: "list", data, has_more: from + limit < rows.length });
    };
    let m;
    if (u.pathname === "/segments" && method === "GET") return page(R.segments);
    if (u.pathname === "/segments" && method === "POST") { const s = { id: "seg_" + R.next++, name: body.name }; R.segments.push(s); return res(201, { object: "segment", id: s.id }); }
    if ((m = u.pathname.match(/^\/segments\/([^/]+)\/contacts$/)) && method === "GET") {
      const id = decodeURIComponent(m[1]);
      const rows = [...R.contacts.values()].filter((c) => c.segs && c.segs.has(id)).map((c) => ({ id: c.id, email: c.email, unsubscribed: c.unsubscribed === true }));
      return page(rows);
    }
    if (u.pathname === "/contact-properties" && method === "GET") return page(R.props);
    if (u.pathname === "/contact-properties" && method === "POST") { if (R.props.some((p) => p.key === body.key)) return res(409, { message: "exists" }); R.props.push({ id: "prop_" + R.next++, key: body.key, type: body.type }); return res(201, {}); }
    if (u.pathname === "/contacts" && method === "GET") return page([...R.contacts.values()]);
    if (u.pathname === "/contacts" && method === "POST") {
      if (R.refuse.has(body.email)) return res(422, { name: "validation_error", message: "Invalid `email` field." });
      if (R.down.has(body.email)) return res(503, { message: "busy" });
      if (R.contacts.has(body.email)) return R.exists < 300 ? res(R.exists, { object: "contact", id: R.contacts.get(body.email).id }) : res(R.exists, { name: "validation_error", message: "Contact already exists" });
      for (const s of body.segments || []) if (!R.segments.some((x) => x.id === s.id)) return res(422, { message: "Segment not found" });
      const c = { id: "ct_" + R.next++, email: body.email, first_name: body.first_name || null, unsubscribed: body.unsubscribed === true, properties: { ...(body.properties || {}) }, segs: new Set((body.segments || []).map((s) => s.id)) };
      R.contacts.set(body.email, c);
      return res(201, { object: "contact", id: c.id });
    }
    if ((m = u.pathname.match(/^\/contacts\/([^/]+)\/segments\/([^/]+)$/)) && method === "POST") {
      const c = R.contacts.get(decodeURIComponent(m[1]));
      if (!c) return res(404, { message: "Contact not found" });
      if (!R.segments.some((x) => x.id === decodeURIComponent(m[2]))) return res(404, { message: "Segment not found" });
      c.segs.add(decodeURIComponent(m[2]));
      return res(201, {});
    }
    if ((m = u.pathname.match(/^\/contacts\/([^/]+)$/))) {
      // an id or an email, as Resend takes either
      const k = decodeURIComponent(m[1]);
      const c = R.contacts.get(k) || [...R.contacts.values()].find((x) => x.id === k);
      if (!c) return res(404, { message: "Contact not found" });
      if (method === "GET") return res(200, { object: "contact", ...c, segs: undefined });
      if (method === "PATCH") {
        if ("unsubscribed" in body) c.unsubscribed = body.unsubscribed;
        if (body.properties) Object.assign(c.properties, body.properties);
        return res(200, { object: "contact", id: c.id });
      }
    }
    return res(404, { message: "no route " + method + " " + u.pathname });
  };
  R.segOf = (name) => (R.segments.find((s) => s.name === name) || {}).id;
  R.inSeg = (email, name) => { const c = R.contacts.get(email); return !!c && c.segs.has(R.segOf(name)); };
  return R;
}

// ── a fake Kit v4: subscribers by status, paged ──
function fakeKit(byStatus) {
  const K = { calls: [], down: new Set(), rows: byStatus };
  K.fetch = async (url, init = {}) => {
    const u = new URL(String(url));
    K.calls.push({ path: u.pathname, query: Object.fromEntries(u.searchParams), key: init.headers && init.headers["X-Kit-Api-Key"] });
    const status = u.searchParams.get("status");
    if (K.down.has(status)) return new Response("{}", { status: 503 });
    const rows = byStatus[status] || [], per = 2, after = Number(u.searchParams.get("after") || 0);
    const slice = rows.slice(after, after + per);
    const more = after + per < rows.length;
    return new Response(JSON.stringify({ subscribers: slice, pagination: { has_next_page: more, end_cursor: more ? String(after + per) : null, per_page: per } }), { status: 200 });
  };
  return K;
}

// ── load lib/contacts.ts and lib/report.ts, with the store's door stubbed ──
let currentKv = async () => null;
const stubs = {
  "@/lib/slpAuth": { kvCmd: (c) => currentKv(c), kvConfigured: () => true, leadSig: () => "x" },
  "@/lib/founder": { readLeads: async () => founderLeads, readClinicians: async () => founderSlps },
};
let founderLeads = [], founderSlps = [];
const cache = new Map();
function loadTs(file) {
  if (cache.has(file)) return cache.get(file).exports;
  const mod = { exports: {} }; cache.set(file, mod);
  const js = ts.transpileModule(readFileSync(file, "utf8"), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true } }).outputText;
  const req = (s) => stubs[s] || (s.startsWith("@/") ? loadTs(path.join(REPO, s.slice(2) + ".ts")) : s === "next/server" ? require(path.join(REPO, "node_modules/next/server")) : require(s));
  new Function("require", "module", "exports", js)(req, mod, mod.exports);
  return mod.exports;
}
const C = loadTs(path.join(REPO, "lib/contacts.ts"));

const sleeps = [];
const ioFor = (db, f) => ({ kv: db.cmd, f, sleep: async (ms) => { sleeps.push(ms); } });
const fresh = () => { const db = store(), R = fakeResend(); return { db, R, io: ioFor(db, R.fetch) }; };
const noUnsubFalse = (R) => R.calls.every((c) => !(c.body && c.body.unsubscribed === false));

process.env.RESEND_API_KEY = "re_full";
delete process.env.KIT_API_KEY;

// ── not configured: nothing is called ──
{
  const { R, io } = fresh();
  delete process.env.RESEND_API_KEY;
  const r = await C.upsertContact({ email: "mom@example.com", role: "parent" }, io);
  ok("with no Resend key, the list is simply not configured — nothing is called", !C.contactsConfigured() && r.ok === false && r.detail === "not configured" && R.calls.length === 0);
  process.env.RESEND_API_KEY = "re_full";
}

// ── one grown-up at a time ──
{
  const { db, R, io } = fresh();
  const r1 = await C.upsertContact({ email: " Mom@Example.com ", role: "parent", source: "parents", firstName: "Milo" }, io);
  const c1 = R.contacts.get("mom@example.com");
  ok("a parent becomes a contact: the address, lower-cased, in Parents", r1.ok && r1.detail === "added" && !!c1 && R.inSeg("mom@example.com", "Parents"), [r1, c1]);
  ok("…with no name at all: a parent's lead only ever carries a child's, so none goes", !!c1 && c1.first_name === null && !R.calls.some((c) => c.body && "first_name" in c.body));
  ok("…its role and where it was given as properties, and no plan", !!c1 && JSON.stringify(c1.properties) === JSON.stringify({ role: "parent", source: "parents" }), c1 && c1.properties);
  ok("…subscribed (never a word about it unless they left)", !!c1 && c1.unsubscribed === false && !("unsubscribed" in R.calls.find((c) => c.method === "POST" && c.path === "/contacts").body));
  ok("the two segments and three properties are made the first time, by name",
    JSON.stringify(R.segments.map((s) => s.name).sort()) === JSON.stringify(["Parents", "Speech therapists"]) &&
    JSON.stringify(R.props.map((p) => p.key).sort()) === JSON.stringify(["plan", "role", "source"]) && R.props.every((p) => p.type === "string"));
  ok("Other, Started Premium and General are never created",
    !R.calls.some((c) => c.method === "POST" && c.path === "/segments" && c.body && ["Other", "Started Premium", "General"].includes(c.body.name)));
  ok("…and the address is marked as in the list", db.sets.get(C.SYNCED).has("mom@example.com"));
  const n = R.calls.length;
  await C.upsertContact({ email: "sam@clinic.org", role: "slp", source: "for-slps", firstName: " Sam " }, io);
  ok("the second one uses the kept segment ids: one call, no lookups", R.calls.length === n + 1 && R.calls[n].path === "/contacts", R.calls.slice(n).map((c) => c.path));
  ok("a clinician goes with their own first name, in Speech therapists", R.contacts.get("sam@clinic.org").first_name === "Sam" && R.inSeg("sam@clinic.org", "Speech therapists"));
  ok("the role word stays other (the Monday email still skips it); a missing or unknown role is a parent",
    C.roleOf("other") === "other" && C.roleOf("slp") === "slp" && C.roleOf(undefined) === "parent" && C.roleOf("cousin") === "parent");
  ok("…and the segment for other, a missing role and an unknown role is Parents",
    C.segmentKey("other") === "parent" && C.segmentKey("") === "parent" && C.segmentKey(undefined) === "parent" && C.segmentKey("cousin") === "parent" && C.segmentKey("slp") === "slp");
  await C.upsertContact({ email: "pat@example.com", role: "other" }, io);
  await C.upsertContact({ email: "check@example.com" }, io);
  await C.upsertContact({ email: "who@example.com", role: "cousin" }, io);
  ok("someone who chose Other, a lead with no role, and an unknown role all go in Parents",
    R.inSeg("pat@example.com", "Parents") && R.contacts.get("pat@example.com").properties.role === "other" &&
    R.inSeg("check@example.com", "Parents") && R.contacts.get("check@example.com").properties.role === "parent" &&
    R.inSeg("who@example.com", "Parents") && R.contacts.get("who@example.com").properties.role === "parent" &&
    !R.segments.some((s) => s.name === "Other"));
  await C.upsertContact({ email: "buyer@example.com", role: "parent", source: "app-trial", plan: "trial" }, io);
  ok("a parent who started the free days: Parents, and the plan property trial — not another segment",
    R.inSeg("buyer@example.com", "Parents") && R.contacts.get("buyer@example.com").segs.size === 1 &&
    R.contacts.get("buyer@example.com").properties.plan === "trial" && !R.segments.some((s) => s.name === "Started Premium"));
  await C.upsertContact({ email: "odd@example.com", role: "parent", plan: "yearly" }, io);
  ok("…and only the words trial and paid are a plan", !("plan" in R.contacts.get("odd@example.com").properties) && R.inSeg("odd@example.com", "Parents"));

  // already a contact: the plan and the segment are added, nothing is lost
  const m = R.calls.length;
  const r2 = await C.upsertContact({ email: "mom@example.com", role: "parent", source: "app-paid", plan: "paid" }, io);
  const c2 = R.contacts.get("mom@example.com");
  ok("someone Resend already has: updated with the plan, still only in Parents", r2.ok && /^updated/.test(r2.detail) && c2.properties.plan === "paid" && c2.segs.size === 1 && R.inSeg("mom@example.com", "Parents") && !R.segments.some((s) => s.name === "Started Premium"), [r2, c2.properties]);
  ok("…without overwriting where they first came from", c2.properties.source === "parents");
  const patch = R.calls.slice(m).find((c) => c.method === "PATCH");
  ok("…and the update carries the plan alone: never a name, never 'subscribed'", !!patch && JSON.stringify(patch.body) === JSON.stringify({ properties: { plan: "paid" } }), patch && patch.body);
  for (const st of [422, 400]) {
    const { R: R2, io: io2 } = fresh();
    R2.exists = st;
    await C.upsertContact({ email: "a@example.com", role: "parent" }, io2);
    const r = await C.upsertContact({ email: "a@example.com", role: "parent" }, io2);
    ok(`…whatever status Resend says "already a contact" with (${st}), it reads as in the list`, r.ok && r.detail === "updated" && R2.calls.some((c) => c.method === "GET" && c.path === "/contacts/a%40example.com"), r);
  }
  {
    // if Resend answers a known address with a success and keeps it as it was
    const { db: d3, R: R3, io: io3 } = fresh();
    R3.exists = 200;
    await C.upsertContact({ email: "back@example.com", role: "parent", source: "parents" }, io3);
    const r = await C.upsertContact({ email: "back@example.com", role: "parent", source: "app-trial", plan: "trial" }, io3);
    ok("…and if it says yes to a known address without changing it, a purchase still reaches the contact",
      r.ok && R3.contacts.get("back@example.com").properties.plan === "trial" && R3.inSeg("back@example.com", "Parents") && !R3.segments.some((s) => s.name === "Started Premium"), [r, R3.contacts.get("back@example.com").properties]);
    await d3.cmd(["SADD", "email:unsub", "back@example.com"]);
    await C.upsertContact({ email: "back@example.com", role: "parent" }, io3);
    ok("…and so does having left", R3.contacts.get("back@example.com").unsubscribed === true);
  }
  ok("no call anywhere ever sets unsubscribed to false", noUnsubFalse(R));
  ok("an address that is not one is refused before any call", !(await C.upsertContact({ email: "not-an-email" }, io)).ok && !(await C.upsertContact({ email: "a@b.c".padStart(300, "x") }, io)).ok);
}

// ── unsubscribes: Sona's list → Resend ──
{
  const { db, R, io } = fresh();
  await db.cmd(["SADD", "email:unsub", "gone@example.com", "johndoe@gmail.com"]);
  await C.upsertContact({ email: "gone@example.com", role: "parent" }, io);
  await C.upsertContact({ email: "John.Doe+sona@gmail.com", role: "parent" }, io);
  ok("someone who unsubscribed from Sona is added unsubscribed (so a broadcast skips them)",
    R.contacts.get("gone@example.com").unsubscribed === true && R.contacts.get("john.doe+sona@gmail.com").unsubscribed === true);
  R.contacts.set("late@example.com", { id: "ct_x", email: "late@example.com", unsubscribed: false, properties: {}, segs: new Set() });
  await db.cmd(["SADD", "email:unsub", "late@example.com"]);
  await C.upsertContact({ email: "late@example.com", role: "parent" }, io);
  ok("…and one Resend already had is switched to unsubscribed", R.contacts.get("late@example.com").unsubscribed === true);
  ok("…never the other way: still no call sets unsubscribed to false", noUnsubFalse(R));
  const before = R.calls.length;
  db.down = true;
  const r = await C.upsertContact({ email: "new@example.com", role: "parent" }, io);
  db.down = false;
  ok("the store not answering: nobody is added as subscribed on a guess, and Resend is not called", !r.ok && r.detail === "store did not answer" && R.calls.length === before, r);

  // Sona's unsubscribe link
  R.contacts.set("leave@example.com", { id: "ct_l", email: "leave@example.com", unsubscribed: false, properties: {}, segs: new Set() });
  ok("Sona's own unsubscribe link unsubscribes the contact in Resend", (await C.markUnsubscribed("Leave@Example.com", io)) && R.contacts.get("leave@example.com").unsubscribed === true);
  R.contacts.set("janedoe@gmail.com", { id: "ct_j", email: "janedoe@gmail.com", unsubscribed: false, properties: {}, segs: new Set() });
  await C.markUnsubscribed("jane.doe@gmail.com", io);
  ok("…and the plain mailbox's contact too (another spelling of the same Gmail inbox)", R.contacts.get("janedoe@gmail.com").unsubscribed === true);
  ok("…a contact Resend does not have yet is fine (it will be made unsubscribed)", await C.markUnsubscribed("nobody@example.com", io));
  R.fail.set("PATCH /contacts/", 500);
  R.contacts.set("owed@example.com", { id: "ct_o", email: "owed@example.com", unsubscribed: false, properties: {}, segs: new Set() });
  await db.cmd(["SADD", "email:unsub", "owed@example.com"]);
  ok("…and when Resend does not answer, the link says so, and owes it", !(await C.markUnsubscribed("owed@example.com", io)) && R.contacts.get("owed@example.com").unsubscribed === false && db.sets.get(C.UNSUB_OWED).has("owed@example.com"));
  ok("…(paid ones are not owed)", !db.sets.get(C.UNSUB_OWED).has("leave@example.com"));
  const u = await C.syncUnsubscribes({}, io);
  ok("…and the daily run pays it first", u.ok && u.owed === 1 && R.contacts.get("owed@example.com").unsubscribed === true && !db.sets.get(C.UNSUB_OWED).has("owed@example.com"), u);
}

// ── unsubscribes: Resend → Sona's list ──
{
  const { db, R, io } = fresh();
  for (let i = 0; i < 230; i++) R.contacts.set(`p${i}@example.com`, { id: "ct_" + i, email: `p${i}@example.com`, unsubscribed: i % 50 === 7, properties: {}, segs: new Set() });
  R.contacts.set("Jo.Ann+x@gmail.com", { id: "ct_jo", email: "Jo.Ann+x@gmail.com", unsubscribed: true, properties: {}, segs: new Set() });
  await db.cmd(["SADD", "email:unsub", "seed@example.com"]);
  const pace0 = sleeps.length;
  const u = await C.reconcileUnsubscribes(io);
  const unsub = db.sets.get("email:unsub");
  ok("everyone who unsubscribed in Resend (a broadcast's link) joins Sona's list, every page of them",
    u.ok && ["p7", "p57", "p107", "p157", "p207"].every((p) => unsub.has(p + "@example.com")) && !unsub.has("p8@example.com") && R.calls.filter((c) => c.path === "/contacts").length === 3, [u, [...unsub]]);
  ok("…with the plain mailbox, so every Gmail spelling of that inbox stops", unsub.has("jo.ann+x@gmail.com") && unsub.has("joann@gmail.com"));
  ok("…paced for Resend's two requests a second, page by page", sleeps.slice(pace0).filter((ms) => ms === 550).length >= 2, sleeps.slice(pace0));
  ok("…and nobody else is touched", u.stopped === 0 && R.calls.every((c) => c.method === "GET"), u);
  const { db: dbz, R: Rz, io: ioz } = fresh();
  Rz.contacts.set("a@example.com", { id: "ct_a", email: "a@example.com", unsubscribed: true, properties: {}, segs: new Set() });
  await dbz.cmd(["SADD", "email:unsub", "x@example.com"]);
  const realCmd = dbz.cmd;
  ioz.kv = async (c) => (c[0] === "SADD" && c[1] === "email:unsub" ? undefined : realCmd(c));
  const uz = await C.reconcileUnsubscribes(ioz);
  ok("…and a store that does not take an unsubscribe is a failed check, never a quiet one", !uz.ok && /store/.test(uz.detail), uz);
  const { db: dby, R: Ry, io: ioy } = fresh();
  for (let i = 0; i < 300; i++) Ry.contacts.set(`q${i}@example.com`, { id: "cq_" + i, email: `q${i}@example.com`, unsubscribed: false, properties: {}, segs: new Set() });
  await dby.cmd(["SADD", "email:unsub", "seed@example.com"]);
  const uy = await C.reconcileUnsubscribes(ioy, Date.now() - 1);
  ok("…and a check out of time stops, for tomorrow", uy.ok && /time/.test(uy.detail) && Ry.calls.length === 0, uy);
  // a list longer than one run: the next run carries on where the last stopped
  Ry.contacts.get("q250@example.com").unsubscribed = true;
  const u1 = await C.reconcileUnsubscribes(ioy, Infinity, 1);
  const u2 = await C.reconcileUnsubscribes(ioy, Infinity, 1);
  const u3 = await C.reconcileUnsubscribes(ioy, Infinity, 1);
  const asked = Ry.calls.filter((c) => c.path === "/contacts").map((c) => new URLSearchParams(c.query).get("after") || "");
  ok("…and a list longer than one run is read on, day after day, then from the top again",
    JSON.stringify(asked) === JSON.stringify(["", "cq_99", "cq_199"]) && dby.sets.get("email:unsub").has("q250@example.com") && u3.detail === "done" && !dby.kv.has(C.RECONCILE_AT), [asked, u1, u2, u3]);
  await C.reconcileUnsubscribes(ioy, Infinity, 1);
  ok("…the next pass starts at the top", (new URLSearchParams(Ry.calls.filter((c) => c.path === "/contacts").at(-1).query).get("after") || "") === "");
  ok("…and Sona's welcome emails and weekly report read that same list",
    /SISMEMBER", "email:unsub"/.test(read("lib/nurture.ts")) && /SISMEMBER", "email:unsub"/.test(read("lib/report.ts")));
}

// ── Kit's leavers, once, before any older address is added ──
{
  const { db, io: io0 } = fresh();
  const K = fakeKit({
    cancelled: [{ email_address: "Left1@Example.com", state: "cancelled" }, { email_address: "left2@example.com", state: "cancelled" }, { email_address: "jim.bo@gmail.com", state: "cancelled" }],
    bounced: [{ email_address: "bounce@example.com", state: "bounced" }, { email_address: "john+sona@acme.org", state: "bounced" }],
    complained: [{ email_address: "spam@example.com", state: "complained" }, { email_address: "fine@example.com", state: "active" }],
    inactive: [{ email_address: "unconfirmed@example.com", state: "inactive" }],
  });
  const io = { ...io0, f: async (u, i) => (String(u).startsWith("https://api.kit.com/") ? K.fetch(u, i) : io0.f(u, i)) };
  delete process.env.KIT_API_KEY;
  ok("without Kit's key there is nothing to import, and it is not done", !(await C.importKit(io)).ok && !db.kv.has(C.KIT_DONE));
  process.env.KIT_API_KEY = "kit_key";
  const k = await C.importKit(io);
  const unsub = db.sets.get("email:unsub");
  ok("Kit's unsubscribes, bounces and complaints all join Sona's list, every page",
    k.ok && ["left1@example.com", "left2@example.com", "bounce@example.com", "spam@example.com", "jim.bo@gmail.com", "jimbo@gmail.com"].every((e) => unsub.has(e)), [k, [...unsub]]);
  ok("…a bounce only as itself: \"john+sona@\" bouncing says nothing of \"john@\"", unsub.has("john+sona@acme.org") && !unsub.has("john@acme.org"));
  ok("…never someone Kit says is still active, nor one who never confirmed", !unsub.has("fine@example.com") && !unsub.has("unconfirmed@example.com") && !K.calls.some((c) => c.query.status === "inactive"));
  ok("…asked with Kit's own key, by status, a thousand a page", K.calls.every((c) => c.key === "kit_key" && c.query.per_page === "1000" && c.path === "/v4/subscribers"));
  ok("…and marked done, so it runs once", !!db.kv.get(C.KIT_DONE));
  const { db: db2, R: Rk, io: io2b } = fresh();
  const K2 = fakeKit({ cancelled: [{ email_address: "x@example.com", state: "cancelled" }] });
  K2.down.add("cancelled");
  const io2 = { ...io2b, f: async (u, i) => (String(u).startsWith("https://api.kit.com/") ? K2.fetch(u, i) : io2b.f(u, i)) };
  ok("if Kit does not answer for unsubscribes, it is not done", !(await C.importKit(io2)).ok && !db2.kv.has(C.KIT_DONE));
  K2.down.clear(); K2.down.add("complained");
  ok("…nor if it answers unsubscribes but not complaints (a spam complaint missed is the next broadcast's)", !(await C.importKit(io2)).ok && !db2.kv.has(C.KIT_DONE));
  K2.down.clear();
  const realCmd = io2.kv;
  io2.kv = async (c) => (c[0] === "SADD" && c[1] === "email:unsub" ? undefined : realCmd(c));
  ok("…nor if the store did not take what Kit said", !(await C.importKit(io2)).ok && !db2.kv.has(C.KIT_DONE));
  io2.kv = realCmd;
  ok("…nor if it runs out of time", !(await C.importKit(io2, Date.now() - 1)).ok && !db2.kv.has(C.KIT_DONE));
  const s = await C.backfill({ people: async () => [{ email: "old@example.com", role: "parent" }] }, io2);
  ok("…and the older addresses wait: not one is added", s.added === 0 && /wait for Kit/.test(s.detail) && !Rk.contacts.has("old@example.com"), s);
  delete process.env.KIT_API_KEY;
  const s2 = await C.backfill({ people: async () => [{ email: "old@example.com", role: "parent" }] }, io2);
  ok("…and with Kit's key gone they wait for good (a leaver put back on a list cannot be undone)", s2.added === 0 && /wait for Kit/.test(s2.detail), s2);

  // someone who left Kit, already added to Resend by a new post before Kit's
  // leavers were in: the first daily run unsubscribes them there
  const { db: d4, R: R4, io: io4b } = fresh();
  const K4 = fakeKit({ cancelled: [{ email_address: "early@example.com", state: "cancelled" }], bounced: [], complained: [] });
  const io4 = { ...io4b, f: async (u, i) => (String(u).startsWith("https://api.kit.com/") ? K4.fetch(u, i) : io4b.f(u, i)) };
  await C.upsertContact({ email: "early@example.com", role: "parent", source: "app-trial", plan: "trial" }, io4);
  ok("(a parent who left Kit, then bought in the app before the first daily run, is in Resend subscribed)", R4.contacts.get("early@example.com").unsubscribed === false);
  process.env.KIT_API_KEY = "kit_key";
  const su = await C.syncUnsubscribes({}, io4);
  ok("…and the first daily run takes Kit's leavers in, then unsubscribes them in Resend", su.ok && /copied 1 new/.test(su.kit) && su.stopped === 1 && R4.contacts.get("early@example.com").unsubscribed === true && !!d4.kv.get(C.KIT_DONE), su);
  // Kit stays open until it is cancelled, and an old Kit email's unsubscribe
  // link still works: someone who leaves Kit later is copied the next day
  R4.contacts.set("later@example.com", { id: "ct_later", email: "later@example.com", unsubscribed: false, properties: {}, segs: new Set() });
  K4.rows.cancelled.push({ email_address: "later@example.com", state: "cancelled" });
  const su2 = await C.syncUnsubscribes({}, io4);
  ok("…and every day while Kit is open: someone who leaves Kit later is copied, and unsubscribed in Resend",
    /copied 1 new/.test(su2.kit) && R4.contacts.get("later@example.com").unsubscribed === true && d4.sets.get("email:unsub").has("later@example.com"), su2);
  delete process.env.KIT_API_KEY;
  const k0 = K4.calls.length;
  const su3 = await C.syncUnsubscribes({}, io4);
  ok("…until Kit's key is gone: then Kit is not asked, and the run says so", K4.calls.length === k0 && /Kit closed/.test(su3.kit), su3);
}

// ── the daily backfill ──
{
  const { db, R, io } = fresh();
  await db.cmd(["SET", C.KIT_DONE, "{}"]);
  await db.cmd(["SADD", "email:unsub", "left@example.com"]);
  await db.cmd(["SADD", C.SYNCED, "already@example.com"]);
  await db.cmd(["SET", "slpacct:sam@clinic.org", JSON.stringify({ email: "sam@clinic.org", code: "SAM1" })]);
  founderLeads = [
    { email: "Mom@Example.com", role: "parent", source: "parents", first_name: "" },
    { email: "mom@example.com", role: "parent", source: "app-setup" },
    { email: "pat@example.com", role: "other", source: "for-slps" },
    { email: "left@example.com", role: "parent", source: "parents" },
    { email: "already@example.com", role: "parent" },
    { email: "buyer@example.com", role: "parent", source: "app-trial", plan: "trial" },
    { email: "sam@clinic.org", role: "slp", source: "for-slps", first_name: "Samantha" },
    { email: "junk", role: "parent" },
  ];
  founderSlps = [{ email: "sam@clinic.org", name: "Sam" }, { email: "lee@school.org", name: "Lee" }];
  db.log.length = 0;
  const people = await C.everyone();
  ok("everyone Sona holds: each address once, an account counted as a clinician with its own name",
    people.length === 7 && people.filter((p) => p.email === "mom@example.com").length === 1 && people.find((p) => p.email === "sam@clinic.org").firstName === "Sam" && people.find((p) => p.email === "lee@school.org").role === "slp", people);
  const s = await C.backfill({}, io);
  ok("the daily run adds everyone Resend does not have yet", s.ok && s.added === 6 && s.left === 0 && R.contacts.size === 6 && !R.contacts.has("already@example.com"), s);
  ok("…in Parents or Speech therapists: Other is Parents, the buyer keeps plan trial, the clinicians are speech therapists",
    R.inSeg("mom@example.com", "Parents") && R.inSeg("pat@example.com", "Parents") && R.contacts.get("pat@example.com").properties.role === "other" &&
    R.inSeg("buyer@example.com", "Parents") && R.contacts.get("buyer@example.com").properties.plan === "trial" &&
    R.inSeg("lee@school.org", "Speech therapists") && R.contacts.get("sam@clinic.org").first_name === "Sam" &&
    !R.segments.some((s) => s.name === "Other" || s.name === "Started Premium" || s.name === "General"));
  ok("…someone who left, added unsubscribed", R.contacts.get("left@example.com").unsubscribed === true);
  ok("…paced, and each one marked so tomorrow skips it", sleeps.includes(600) && ["mom@example.com", "lee@school.org"].every((e) => db.sets.get(C.SYNCED).has(e)));
  ok("…without touching a clinician's account", db.kv.get("slpacct:sam@clinic.org") === JSON.stringify({ email: "sam@clinic.org", code: "SAM1" }) && !db.log.some((c) => c[0] === "SET" && String(c[1]).startsWith("slpacct:")));
  const n = R.calls.length;
  const again = await C.backfill({}, io);
  ok("a second run adds no one again, and calls nothing", again.added === 0 && R.calls.length === n, R.calls.slice(n).map((c) => c.method + " " + c.path));

  const { db: d2, R: R2, io: i2 } = fresh();
  await d2.cmd(["SET", C.KIT_DONE, "{}"]);
  const many = Array.from({ length: 20 }, (_, i) => ({ email: `b${i}@example.com`, role: "parent" }));
  const s3 = await C.backfill({ batch: 5, people: async () => many }, i2);
  ok("a batch a day: no more than the batch, the rest left for tomorrow", s3.added === 5 && s3.left === 15 && R2.contacts.size === 5, s3);
  R2.key = "re_send_only";
  const s4 = await C.backfill({ people: async () => many }, i2);
  ok("a key that can only send emails stops the run at once and says so in plain words",
    s4.added === 0 && /Full access/.test(s4.detail) && R2.calls.filter((c) => c.method === "POST" && c.path === "/contacts").length <= 5 + 1, s4);
  R2.key = "re_full";
  const s5 = await C.backfill({ deadline: Date.now() - 1, people: async () => many }, i2);
  ok("…and a run out of time adds nothing more", s5.added === 0, s5);
}

// ── a post that did not fully land is tried again ──
{
  const { db, R, io } = fresh();
  await C.upsertContact({ email: "setup@example.com", role: "parent", source: "app-setup" }, io);
  ok("(a parent's setup email is in Resend)", db.sets.get(C.SYNCED).has("setup@example.com") && !db.hashes.has(C.RETRY));
  const listKeyBefore = [...db.hashes.keys()].find((k) => k.startsWith("resend:list:"));
  R.fail.set("PATCH /contacts/setup", 503);
  const r = await C.upsertContact({ email: "setup@example.com", role: "parent", source: "app-trial", plan: "trial" }, io);
  ok("the purchase post (sent once by the phone) meets a Resend that is down: the plan is not on the contact yet, and owed",
    !R.contacts.get("setup@example.com").properties.plan && JSON.parse(db.hashes.get(C.RETRY)["setup@example.com"]).plan === "trial", [r, db.hashes.get(C.RETRY)]);
  ok("…the founder reads what failed, not \"already exists\"", /update|503/.test(r.detail) && !/already exists/.test(r.detail), r);
  ok("…and a busy Resend does not throw away the kept segments", !!db.hashes.get(listKeyBefore));
  const b = await C.backfill({}, io);
  ok("…the next daily run tries it again, even before Kit's leavers are in (it is a new post), and the plan lands",
    b.retried === 1 && R.inSeg("setup@example.com", "Parents") && R.contacts.get("setup@example.com").properties.plan === "trial" && !(db.hashes.get(C.RETRY) || {})["setup@example.com"], [b, db.hashes.get(C.RETRY)]);
  R.fail.set("POST /contacts", 503);
  await C.upsertContact({ email: "two@example.com", role: "parent", plan: "paid" }, io);
  R.fail.set("POST /contacts", 503);
  await C.upsertContact({ email: "two@example.com", role: "parent", source: "parents" }, io);
  ok("…two failed posts keep the purchase from either", JSON.parse(db.hashes.get(C.RETRY)["two@example.com"]).plan === "paid");
  // a later post without the purchase, that lands, delivers what was owed
  await C.upsertContact({ email: "again@example.com", role: "parent", source: "app-setup" }, io);
  R.fail.set("PATCH /contacts/again", 503);
  await C.upsertContact({ email: "again@example.com", role: "parent", source: "app-paid", plan: "paid" }, io);
  ok("(a purchase post meets a busy Resend and is owed)", JSON.parse(db.hashes.get(C.RETRY)["again@example.com"]).plan === "paid" && !R.contacts.get("again@example.com").properties.plan);
  const later = await C.upsertContact({ email: "again@example.com", role: "parent", source: "join" }, io);
  ok("…a later post with no purchase, that lands, takes the owed purchase with it, then pays the debt",
    later.ok && R.inSeg("again@example.com", "Parents") && R.contacts.get("again@example.com").properties.plan === "paid" && R.contacts.get("again@example.com").segs.size === 1 && !(db.hashes.get(C.RETRY) || {})["again@example.com"], later);
  // an address Resend will never take is not owed at all
  R.refuse.add("nope@example.com");
  await C.upsertContact({ email: "nope@example.com", role: "parent", plan: "trial" }, io);
  ok("an address Resend refuses for good (a refusal, then no such contact) is not owed", !(db.hashes.get(C.RETRY) || {})["nope@example.com"]);
  ok("…and one that is not an address at all never reaches Resend", !(await C.upsertContact({ email: "mom@gmail.com,", role: "parent" }, io)).ok && !R.calls.some((c) => c.body && c.body.email === "mom@gmail.com,"));
  // one that keeps failing is tried on RETRY_TRIES daily runs, then dropped
  R.down.add("stuck@example.com");
  await C.upsertContact({ email: "stuck@example.com", role: "parent" }, io);
  let runs = 0;
  for (let i = 0; i < 3; i++) await C.backfill({}, io);
  ok("…a try counts once a day, however many runs that day", JSON.parse(db.hashes.get(C.RETRY)["stuck@example.com"]).tries === 1, db.hashes.get(C.RETRY)["stuck@example.com"]);
  const RealDate = Date;
  let dayN = 0;
  globalThis.Date = class extends RealDate { constructor(...a) { super(...(a.length ? a : [RealDate.now() + dayN * 864e5])); } static now() { return RealDate.now() + dayN * 864e5; } };
  try {
    while ((db.hashes.get(C.RETRY) || {})["stuck@example.com"] && runs < 20) { dayN++; await C.backfill({}, io); runs++; }
  } finally { globalThis.Date = RealDate; }
  ok("…one that keeps failing is tried on " + C.RETRY_TRIES + " days, then dropped (the ledger still has it)", runs === C.RETRY_TRIES - 1, runs);
  // a key that can only send is the same for every entry: no try is counted
  const { db: dk, R: Rk2, io: ik } = fresh();
  Rk2.fail.set("POST /contacts", 503);
  await C.upsertContact({ email: "keyed@example.com", role: "parent", plan: "trial" }, ik);
  Rk2.key = "re_send_only";
  for (let i = 0; i < 2; i++) await C.backfill({}, ik);
  ok("…a key that can only send costs an owed purchase no try", JSON.parse(dk.hashes.get(C.RETRY)["keyed@example.com"]).tries === 0 && JSON.parse(dk.hashes.get(C.RETRY)["keyed@example.com"]).plan === "trial");
  // Started Premium is not a segment. A purchase lands in Parents with the
  // plan property, and a later run does not make Other, Started Premium or General.
  const { db: ds, R: Rs, io: is } = fresh();
  await C.upsertContact({ email: "seed@example.com", role: "parent" }, is);
  const segNames = () => JSON.stringify(Rs.segments.map((s) => s.name).sort());
  const beforeSegs = segNames();
  const rNew = await C.upsertContact({ email: "newbuyer@example.com", role: "parent", plan: "paid" }, is);
  ok("a purchase does not need Started Premium: it lands in Parents with plan paid, and nothing is owed",
    rNew.ok && Rs.inSeg("newbuyer@example.com", "Parents") && Rs.contacts.get("newbuyer@example.com").properties.plan === "paid" &&
    !(ds.hashes.get(C.RETRY) || {})["newbuyer@example.com"] && segNames() === beforeSegs);
  await C.backfill({}, is);
  ok("…and the daily run does not create Other, Started Premium or General",
    segNames() === beforeSegs && !Rs.calls.some((c) => c.method === "POST" && c.path === "/segments" && c.body && ["Other", "Started Premium", "General"].includes(c.body.name)));
  // a post owed while another for the same address was on its way stays owed
  const { db: dr, R: Rr, io: ir } = fresh();
  await C.upsertContact({ email: "race@example.com", role: "parent", source: "app-setup" }, ir);
  const realF = ir.f;
  let owedMid = false;
  ir.f = async (u, init) => {
    if (!owedMid && String(u).includes("/contacts/race%40example.com") && init.method === "GET") {
      owedMid = true;
      // a purchase post for the same address fails meanwhile
      Rr.fail.set("POST /contacts", 503);
      await C.upsertContact({ email: "race@example.com", role: "parent", plan: "paid" }, { ...ir, f: realF });
    }
    return realF(u, init);
  };
  await C.upsertContact({ email: "race@example.com", role: "parent", source: "join" }, ir);
  ir.f = realF;
  ok("…a purchase owed while another post for the same address was on its way stays owed", owedMid && JSON.parse((dr.hashes.get(C.RETRY) || {})["race@example.com"] || "{}").plan === "paid", dr.hashes.get(C.RETRY));
  // purchases are tried first, on their own budget
  const { db: dq, R: Rq, io: iq } = fresh();
  for (let i = 0; i < 60; i++) { Rq.down.add(`s${i}@example.com`); await C.upsertContact({ email: `s${i}@example.com`, role: "parent" }, iq); }
  Rq.fail.set("POST /contacts", 503);
  await C.upsertContact({ email: "buyer2@example.com", role: "parent", plan: "paid" }, iq);
  await dq.cmd(["SET", C.KIT_DONE, "{}"]);
  const bq = await C.backfill({ people: async () => [{ email: "old1@example.com", role: "parent" }] }, iq);
  ok("…and the owed are tried purchases first, at most 50 a day, never crowding out the older addresses",
    Rq.inSeg("buyer2@example.com", "Parents") && Rq.contacts.get("buyer2@example.com").properties.plan === "paid" && !Rq.segments.some((s) => s.name === "Started Premium") && bq.added === 1 && Rq.calls.filter((c) => c.method === "POST" && c.path === "/contacts" && /^s\d+@/.test(c.body.email)).length <= 60 + 49, bq);

  founderLeads = [
    { email: "p@example.com", role: "parent", source: "parents" },
    { email: "p@example.com", role: "parent", source: "app-trial", plan: "trial" },
    { email: "q@example.com", role: "", source: "speech-check" },
    { email: "q@example.com", role: "other", source: "for-slps" },
  ];
  founderSlps = [];
  const people = await C.everyone();
  ok("the older addresses: a purchase on an older row is kept, and a role from any row",
    people.find((x) => x.email === "p@example.com").plan === "trial" && people.find((x) => x.email === "q@example.com").role === "other", people);
}

// ── the first setup, twice at once ──
{
  const { db, R, io } = fresh();
  const [a, b] = await Promise.all([
    C.upsertContact({ email: "one@example.com", role: "parent" }, io),
    C.upsertContact({ email: "two@example.com", role: "parent" }, io),
  ]);
  ok("two first leads at once make one set of segments, never two Parents", R.segments.filter((x) => x.name === "Parents").length === 1 && (a.ok || b.ok), [a, b, R.segments]);
  ok("…the one that waited is not counted, and the daily backfill adds it", [a, b].filter((x) => !x.ok).every((x) => /being set up/.test(x.detail)) && !db.kv.has("resend:listlock"));
  const { db: d2, R: R2, io: i2 } = fresh();
  R2.props.push({ id: "p0", key: "role", type: "string" });
  const r = await C.upsertContact({ email: "p@example.com", role: "parent" }, i2);
  ok("a property Travis already made is used, not made twice", r.ok && R2.props.filter((p) => p.key === "role").length === 1, r);
}

// ── people already in Other move to Parents, once ──
{
  const { db, R, io } = fresh();
  await db.cmd(["SET", C.KIT_DONE, "{}"]);
  R.segments.push(
    { id: "seg_parents", name: "Parents" },
    { id: "seg_slp", name: "Speech therapists" },
    { id: "seg_other", name: "Other" },
  );
  R.contacts.set("stay@example.com", { id: "ct_stay", email: "stay@example.com", unsubscribed: true, properties: { role: "other" }, segs: new Set(["seg_other"]) });
  R.contacts.set("hi@example.com", { id: "ct_hi", email: "hi@example.com", unsubscribed: false, properties: { role: "other" }, segs: new Set(["seg_other"]) });
  R.contacts.set("both@example.com", { id: "ct_both", email: "both@example.com", unsubscribed: false, properties: {}, segs: new Set(["seg_other", "seg_parents"]) });
  await db.cmd(["SADD", C.SYNCED, "stay@example.com", "hi@example.com", "both@example.com"]);
  const r = await C.backfill({ people: async () => [] }, io);
  const posts = R.calls.filter((c) => c.method === "POST" && /\/segments\//.test(c.path));
  ok("people already only in Other are added to Parents, and whether they left is unchanged",
    r.ok && R.inSeg("stay@example.com", "Parents") && R.inSeg("hi@example.com", "Parents") && R.inSeg("both@example.com", "Parents") &&
    R.contacts.get("stay@example.com").unsubscribed === true && R.contacts.get("hi@example.com").unsubscribed === false &&
    R.contacts.get("stay@example.com").segs.has("seg_other") &&
    !R.calls.some((c) => c.method === "PATCH") &&
    !R.calls.some((c) => c.method === "POST" && c.path === "/segments") &&
    posts.every((c) => c.path.endsWith("/segments/seg_parents")) &&
    db.kv.get(C.OTHER_MOVE) === "done", r);
  const n = R.calls.length;
  const again = await C.backfill({ people: async () => [] }, io);
  ok("…and the next day does not ask Resend again", again.added === 0 && R.calls.length === n, R.calls.slice(n).map((c) => c.method + " " + c.path));

  const { db: d2, R: R2, io: i2 } = fresh();
  R2.segments.push({ id: "seg_parents", name: "Parents" }, { id: "seg_slp", name: "Speech therapists" }, { id: "seg_other", name: "Other" });
  for (let i = 0; i < 3; i++) R2.contacts.set(`o${i}@example.com`, { id: "ct_o" + i, email: `o${i}@example.com`, unsubscribed: false, properties: {}, segs: new Set(["seg_other"]) });
  const first = await C.moveOtherIntoParents(i2, { cap: 1 });
  ok("a run out of room keeps its place and moves the rest the next day, still without creating Other",
    first.moved === 1 && first.detail === "continues tomorrow" && d2.kv.get(C.OTHER_MOVE) === "ct_o0" &&
    R2.inSeg("o0@example.com", "Parents") && !R2.inSeg("o1@example.com", "Parents") &&
    !R2.calls.some((c) => c.method === "POST" && c.path === "/segments"), first);
  const rest = await C.moveOtherIntoParents(i2, { cap: 10 });
  ok("…until the last one is in Parents, and then it is done",
    rest.moved === 2 && rest.detail === "done" && d2.kv.get(C.OTHER_MOVE) === "done" &&
    ["o0", "o1", "o2"].every((n) => R2.inSeg(n + "@example.com", "Parents")) &&
    R2.segments.filter((s) => s.name === "Other").length === 1, rest);
}

// ── the old segments, and a cache that still names them ──
{
  const { R, io } = fresh();
  R.segments.push(
    { id: "seg_other", name: "Other" },
    { id: "seg_plan", name: "Started Premium" },
    { id: "seg_gen", name: "General" },
  );
  const r = await C.upsertContact({ email: "buyer@example.com", role: "other", plan: "paid" }, io);
  const c = R.contacts.get("buyer@example.com");
  ok("while Other, Started Premium and General still exist, a contact is not filed in them",
    r.ok && R.inSeg("buyer@example.com", "Parents") && c.properties.plan === "paid" && c.properties.role === "other" &&
    !c.segs.has("seg_other") && !c.segs.has("seg_plan") && !c.segs.has("seg_gen") &&
    R.segments.filter((s) => s.name === "Parents").length === 1 && R.segments.filter((s) => s.name === "Other").length === 1 &&
    !R.calls.some((c) => c.method === "POST" && c.path === "/segments" && ["Other", "Started Premium", "General"].includes(c.body && c.body.name)), c && [...c.segs]);

  const { db, R: R2, io: io2 } = fresh();
  R2.segments.push({ id: "seg_parents", name: "Parents" }, { id: "seg_slp", name: "Speech therapists" });
  const hash = createHash("sha256").update("re_full").digest("hex").slice(0, 12);
  const oldKey = "resend:list:" + hash, newKey = "resend:list:v2:" + hash;
  const stale = ["seg:parent", "seg_gone_parents", "seg:slp", "seg_gone_slp", "seg:other", "seg_gone_other", "seg:plan", "seg_gone_plan", "seg:general", "seg_gone_general", "props", "1"];
  await db.cmd(["HSET", oldKey, ...stale]);
  await db.cmd(["HSET", newKey, ...stale]);
  const r2 = await C.upsertContact({ email: "pat@example.com", role: "other", source: "for-slps", plan: "trial" }, io2);
  const post = R2.calls.find((c) => c.method === "POST" && c.path === "/contacts");
  ok("a stale cache of deleted segments is not used: the contact lands in the live Parents, with the plan",
    r2.ok && r2.detail === "added" && R2.inSeg("pat@example.com", "Parents") &&
    R2.contacts.get("pat@example.com").properties.plan === "trial" && R2.contacts.get("pat@example.com").properties.role === "other" &&
    post && post.body.segments.length === 1 && post.body.segments[0].id === "seg_parents" &&
    !post.body.segments.some((s) => String(s.id).includes("gone")) &&
    !R2.calls.some((c) => c.method === "POST" && c.path === "/segments"), post && post.body);
  const kept = db.hashes.get(newKey) || {};
  ok("…the cache that is kept names only Parents and Speech therapists, and the old key is left unread",
    kept["seg:parent"] === "seg_parents" && kept["seg:slp"] === "seg_slp" && kept.props === "1" &&
    !("seg:other" in kept) && !("seg:plan" in kept) && !("seg:general" in kept) &&
    db.hashes.get(oldKey)["seg:plan"] === "seg_gone_plan", kept);
}

// ── Resend's limits and refusals ──
{
  const { R, io } = fresh();
  R.fail.set("POST /contacts", 429);
  const before = sleeps.length;
  const r = await C.upsertContact({ email: "busy@example.com", role: "parent" }, io);
  ok("a 'slow down' (429) is tried once more after a pause, and the second try counts", r.ok && R.contacts.has("busy@example.com") && sleeps.slice(before).includes(1100), r);
  R.key = "re_send_only";
  const r2 = await C.upsertContact({ email: "x@example.com", role: "parent" }, io);
  ok("a send-only key: not in the list, and the leads page says to give the key Full access", !r2.ok && /Full access/.test(r2.detail), r2);
  R.key = "re_full";
  R.fail.set("POST /contacts", 503);
  const r3 = await C.upsertContact({ email: "down@example.com", role: "parent" }, io);
  ok("Resend down: not counted as in the list (the daily run adds it later)", !r3.ok && !R.contacts.has("down@example.com"), r3);
  // Travis deletes a segment in Resend's dashboard: the kept id is stale
  R.segments = R.segments.filter((s) => s.name !== "Parents");
  const r4 = await C.upsertContact({ email: "stale@example.com", role: "parent" }, io);
  const r5 = await C.upsertContact({ email: "stale@example.com", role: "parent" }, io);
  ok("a segment deleted in Resend: that try fails, the next one makes it again and adds them", !r4.ok && r5.ok && R.inSeg("stale@example.com", "Parents"), [r4, r5]);
  ok("…and every call carries the key, sent as a Bearer header", R.calls.every((c) => /^Bearer re_/.test(c.auth)));
}

// ── /api/lead itself, against the fake Resend: nothing about a child goes ──
{
  const db = store(), R = fakeResend();
  currentKv = db.cmd;
  const routeStubs = {
    "@/lib/slpAuth": { kvCmd: (c) => (c[0] === "LPUSH" || c[0] === "LTRIM" ? Promise.resolve(1) : db.cmd(c)), kvConfigured: () => true, leadSig: () => "not-a-signature" },
    "@/lib/rateLimit": { rateLimit: async () => null },
    "@/lib/contacts": C,
    "@/lib/launch": { APP_READY: true, sendWelcomeEmail: async () => false },
    "@/lib/bfmail": { sendBfEmail: async () => false },
    "@/lib/mail": { mailConfigured: () => true },
    "@/lib/nurture": { enroll: async () => false, inAppSource: () => false, stopSeries: async () => {} },
  };
  const mod = { exports: {} };
  const js = ts.transpileModule(read("app/api/lead/route.ts"), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true } }).outputText;
  new Function("require", "module", "exports", js)((x) => routeStubs[x] || (x === "next/server" ? require(path.join(REPO, "node_modules/next/server")) : require(x)), mod, mod.exports);
  const { NextRequest } = require(path.join(REPO, "node_modules/next/server"));
  const post = async (body) => {
    const real = globalThis.fetch;
    globalThis.fetch = R.fetch;
    try {
      const r = await mod.exports.POST(new NextRequest("https://speaksona.com/api/lead", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) }));
      return { status: r.status, json: await r.json() };
    } finally { globalThis.fetch = real; }
  };
  const r = await post({ email: "parent@example.com", role: "parent", source: "app-setup", name: "Milo", child: "Milo", age: "6", practice: ["R"], report: "Milo practiced R", summary: "Milo's report" });
  ok("a parent's email from the app is captured into Resend's Parents", r.status === 200 && r.json.captured === true && R.inSeg("parent@example.com", "Parents"), r);
  ok("…and nothing about the child reaches Resend: no name, no age, no sound, no report",
    !/Milo|"age"|practice|report|summary/i.test(JSON.stringify(R.calls.map((c) => c.body))), R.calls.map((c) => c.body));
  const r2 = await post({ email: "sam@clinic.org", role: "slp", name: "Sam", source: "for-slps" });
  ok("a clinician's own name travels with them", r2.json.captured === true && R.contacts.get("sam@clinic.org").first_name === "Sam");
  R.key = "nope";
  const r3 = await post({ email: "lost@example.com", role: "parent" });
  ok("Resend refusing: the visitor still gets an answer, and captured is false", r3.status === 200 && r3.json.ok === true && r3.json.captured === false, r3);

  // GoHighLevel's webhook (15 Nov 2026): its workflow reads first_name,
  // last_name, email and phone from the address's query, so the details ride
  // there (and the body still goes). Sent from the server, never a page.
  const HOOK = "https://hooks.test.invalid/webhook-trigger/abc";
  const hooked = [];
  const viaHook = (base) => async (u, init) => {
    if (String(u).startsWith(HOOK)) { hooked.push({ url: String(u), method: init && init.method, body: init && init.body }); return new Response("{}", { status: base }); }
    return R.fetch(u, init);
  };
  const postVia = async (status, body) => {
    const real = globalThis.fetch, had = process.env.LEAD_WEBHOOK_URL;
    globalThis.fetch = viaHook(status);
    process.env.LEAD_WEBHOOK_URL = HOOK;
    try {
      const r = await mod.exports.POST(new NextRequest("https://speaksona.com/api/lead", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) }));
      return { status: r.status, json: await r.json() };
    } finally {
      globalThis.fetch = real;
      if (had === undefined) delete process.env.LEAD_WEBHOOK_URL; else process.env.LEAD_WEBHOOK_URL = had;
    }
  };
  const h1 = await postVia(200, { email: "mom+sona@example.com", role: "parent", source: "app-setup", name: "Milo", child: "Milo", age: "6", practice: ["R"], report: "Milo practiced R" });
  const q1 = hooked[0] ? new URL(hooked[0].url) : null;
  ok("the webhook is POSTed with the email in the address's query, a + sent as %2B",
    !!q1 && hooked[0].method === "POST" && q1.origin + q1.pathname === HOOK && q1.searchParams.get("email") === "mom+sona@example.com" &&
    /[?&]email=mom%2Bsona%40example\.com(&|$)/.test(hooked[0].url) && h1.json.captured === true, hooked[0]);
  ok("…a parent's lead carries no first name, no last name and no phone (Sona asks for none)",
    !!q1 && [...q1.searchParams.keys()].join() === "email", hooked[0] && hooked[0].url);
  ok("…and nothing about the child reaches it, in the address or the body: no name, age, sound or report",
    hooked.length === 1 && !/Milo|practiced/i.test(hooked[0].url + hooked[0].body) &&
    (() => { const b = JSON.parse(hooked[0].body); return b.child === "" && b.age === "" && b.report === "" && b.name === "" && b.practice.length === 0; })(), hooked[0]);
  hooked.length = 0;
  await postVia(200, { email: "sam@clinic.org", role: "slp", name: "Sam O'Neil & Co", source: "for-slps" });
  const q2 = hooked[0] ? new URL(hooked[0].url) : null;
  ok("a clinician's own first name rides in the query, every value URL-encoded",
    !!q2 && q2.searchParams.get("first_name") === "Sam O'Neil & Co" && q2.searchParams.get("email") === "sam@clinic.org" &&
    /first_name=Sam%20O'Neil%20%26%20Co&email=sam%40clinic\.org$/.test(hooked[0].url), hooked[0] && hooked[0].url);
  hooked.length = 0;
  R.key = "nope";
  const h3 = await postVia(500, { email: "refused@example.com", role: "parent" });
  ok("the CRM refusing (and Resend too): still an answer, and captured is false", hooked.length === 1 && h3.status === 200 && h3.json.captured === false, h3);
  currentKv = async () => null;
}

// ── only sign-ups go to the CRM: a feedback note never does ──
{
  const fb = read("app/api/feedback/route.ts");
  ok("/api/feedback never falls back to the CRM's webhook (a parent's note may name their child)",
    !/process\.env\.LEAD_WEBHOOK_URL/.test(fb) && /process\.env\.FEEDBACK_WEBHOOK_URL \|\|\s+process\.env\.PILOT_WEBHOOK_URL;/.test(fb));
  // GHLEXIT1 (24 Nov 2026, Travis: "I want to get rid of go high level"):
  // LEAD_WEBHOOK_URL is off, so the policy names no contact list there, and
  // Resend delivers what GoHighLevel delivered from 16 to 24 Nov 2026.
  const privacy = read("public/privacy.html");
  ok("the privacy policy names no GoHighLevel contact list, and Resend delivers Sona's emails",
    !/GoHighLevel|HighLevel|<strong>Contact list<\/strong>/.test(privacy) &&
    /<strong>Email delivery<\/strong> — Resend delivers a clinician&rsquo;s sign-in link/.test(privacy) &&
    /<strong>Email list<\/strong> — Resend keeps Sona&rsquo;s email list[^<]*never anything about a child/.test(privacy));
}

// ── the wiring ──
{
  const cron = read("app/api/cron/nurture/route.ts"), unsub = read("app/api/email/unsub/route.ts"), founder = read("lib/founder.ts");
  ok("the daily run checks unsubscribes first (so a broadcast's stop today's emails), 45 seconds at most, never stopping them",
    /try \{ unsub = await syncUnsubscribes\(\{ deadline: started \+ 45000 \}\); \} catch/.test(cron) && cron.indexOf("syncUnsubscribes({") < cron.indexOf("runDue("));
  ok("…the welcome emails stop in time for the report, and the backfill takes only what is left before the 300 seconds",
    /runDue\(undefined, undefined, undefined, \{ deadline: started \+ 150000 \}\)/.test(cron) && /try \{ older = await backfill\(\{ deadline: started \+ 265000 \}\); \} catch/.test(cron) &&
    cron.indexOf("runReports(") < cron.indexOf("backfill({") && /export const maxDuration = 300;/.test(cron));
  ok("Sona's unsubscribe link tells Resend after Sona's own list has it", unsub.indexOf('["SADD", "email:unsub"') < unsub.indexOf("markUnsubscribed(v.email)") && /try \{ await markUnsubscribed\(v\.email\); \} catch/.test(unsub));
  const leadsRoute = read("app/api/founders/leads/route.ts");
  ok("the leads page counts everyone the list holds", /kvCmd\(\["SCARD", LIST_SYNCED\]\)/.test(leadsRoute) && /typeof j\.inList === "number"/.test(read("public/leads.html")));
  ok("the leads page's 'in the list' for a clinician reads the list's own mark", /export const LIST_SYNCED = "resend:synced";/.test(founder) && C.SYNCED === "resend:synced" && /inCrm: inList \?/.test(founder));
  ok("Kit's code is gone", !existsSync(path.join(REPO, "lib/kit.ts")) && !existsSync(path.join(REPO, "app/api/founders/kit-sync/route.ts")));
  const src = read("lib/contacts.ts");
  ok("the list never re-subscribes anyone: 'unsubscribed' is only ever written as true", !/unsubscribed: false/.test(src) && (src.match(/unsubscribed: true/g) || []).length >= 2);
  ok("the list files contacts into Parents and Speech therapists only, under the v2 cache key",
    /parent: "Parents"/.test(src) && /slp: "Speech therapists"/.test(src) &&
    !/other: "Other"/.test(src) && !/plan: "Started Premium"/.test(src) &&
    /resend:list:v2:/.test(src) && /RETIRED_SEGMENTS/.test(src));
  ok("the leads page says Parents or Speech therapists, and trial or paid — not the retired segments",
    /in Parents or Speech therapists/.test(read("public/leads.html")) && /marked trial or paid/.test(read("public/leads.html")) &&
    /already in the old Other group is added to Parents/.test(read("public/leads.html")) &&
    !/Started Premium/.test(read("public/leads.html")));
}

console.log(`\n${passes} passed, ${fails} failed`);
process.exit(fails ? 1 : 0);
