import { createHash } from "crypto";
import { kvCmd } from "@/lib/slpAuth";
import { mailbox, suppressed } from "@/lib/report";
import { readClinicians, readLeads } from "@/lib/founder";

/**
 * THE EMAIL LIST IS RESEND'S CONTACTS (Travis, 16 Oct 2026: "I am done using
 * Kit. I'm going to be using Resend", then "how can we get it so every new
 * email goes into like a resend contact list ... I want to be able to not
 * have to go into that HTML page"). Kit held the list from 24 Sep to 16 Oct
 * 2026; Resend already sent every email Sona sends, so now it holds the list
 * too, and Travis sees and emails it from Resend's own dashboard.
 *
 * Every grown-up's email that reaches /api/lead becomes a Resend contact,
 * in one of two segments: Speech therapists, or Parents. Parents is also
 * everyone who said "other", and every lead with no role or a role Sona
 * does not know (the Speech Check, the reminder pledge). "Other", "Started
 * Premium" and "General" are not segments anymore (Travis, 10 Dec 2026:
 * contacts live in only those two) and this file must never create them
 * again. Anyone already sitting only in Other is added to Parents by the
 * daily run, once, without changing whether they unsubscribed. Each
 * contact carries three properties: `role`, `source` (where
 * the address was given) and `plan` ("trial" or "paid"). A purchase is the
 * plan property only — it does not add a segment. What reaches Resend: the
 * email address, a CLINICIAN's own first name (never a parent's, never a
 * child's: the lead route passes one only for role "slp"), and those three
 * words. Nothing about a child, ever.
 *
 * Unsubscribes, both ways:
 *  - an address in Sona's `email:unsub` (lib/report.ts suppressed: the exact
 *    address or its plain mailbox) is created as unsubscribed, and Sona's
 *    own unsubscribe link marks the contact unsubscribed (markUnsubscribed);
 *  - a contact who unsubscribed in Resend (from a broadcast Travis sent)
 *    joins `email:unsub` on the daily run (pullUnsubscribes), so the welcome
 *    series and the weekly report stop for them too. One list.
 *  - Kit's own leavers are copied into `email:unsub` every day while Kit's
 *    key is set (importKit), and the addresses Sona already held wait for
 *    the first full copy (the backfill), so nobody who left Kit is put back
 *    on a list.
 *
 * Resend allows about two requests a second for the whole account, shared
 * with every email Sona sends, so every call here is retried once after a
 * 429 and the daily backfill paces itself.
 */

type Kv = (cmd: (string | number)[]) => Promise<unknown>;
type Fetch = typeof fetch;
export type Io = { kv: Kv; f: Fetch; sleep: (ms: number) => Promise<void> };
const realIo = (): Io => ({ kv: kvCmd, f: fetch, sleep: (ms) => new Promise((r) => setTimeout(r, ms)) });

const API = "https://api.resend.com";
const KIT_API = "https://api.kit.com/v4";
const STEP_MS = 2500;
const RETRY_MS = 1100;

export type Role = "parent" | "slp" | "other";
export type Plan = "trial" | "paid" | "";

/** The only segments Sona files a contact into, or creates when one is missing. */
export const SEGMENTS = {
  parent: "Parents",
  slp: "Speech therapists",
} as const;
export type SegmentKey = keyof typeof SEGMENTS;

/**
 * Segments Travis is deleting in Resend. A contact is never filed in one,
 * and ensureList never creates one — not when it is missing, and not when
 * a cached id for it is stale.
 */
const RETIRED_SEGMENTS = new Set(["other", "started premium", "general"]);

export const PROPERTIES = ["role", "source", "plan"] as const;

/** Addresses Resend already has (from /api/lead or the backfill). lib/founder
 * reads the same key for the leads page (it cannot import this file, which
 * reads it). */
export const SYNCED = "resend:synced";
/** Set once Kit's unsubscribes are in `email:unsub` (JSON: when, how many). */
export const KIT_DONE = "resend:kitunsub";
/**
 * The one-time move of anyone still in Other onto Parents. "done", or the
 * id of the last contact already moved (the next run continues after it).
 */
export const OTHER_MOVE = "resend:othermove";

export type ListResult = { ok: boolean; status: number; detail: string };

export function contactsConfigured(): boolean {
  return !!(process.env.RESEND_API_KEY || "").trim();
}

/**
 * Who a lead is, for the contact's `role` property: clinicians (SLPs and
 * SLPAs), "other", and parents. A missing role, or any word that is not
 * those three, is a parent (the Speech Check, the reminder pledge). The
 * segment is chosen separately: see segmentKey.
 */
export function roleOf(role: unknown): Role {
  return role === "slp" ? "slp" : role === "other" ? "other" : "parent";
}

/**
 * Which of the two segments a lead belongs in. Clinicians are Speech
 * therapists. "other", a missing role and anything unknown are Parents.
 */
export function segmentKey(role: unknown): SegmentKey {
  return roleOf(role) === "slp" ? "slp" : "parent";
}

/**
 * THE PLAN (5 Oct 2026): sona.js posts "trial" when Apple started a parent's
 * free days and "paid" when it charged them at once. Only these two words
 * ever arrive; anything else is no plan.
 */
export function planWord(plan: unknown): Plan {
  return plan === "trial" ? "trial" : plan === "paid" ? "paid" : "";
}

// Stricter than the lead door's own check: an address Resend would refuse
// for good ("mom@gmail.com," or "a@b..com") is not tried at all.
export function cleanEmail(raw: unknown): string {
  const e = typeof raw === "string" ? raw.trim().toLowerCase() : "";
  return e.length <= 254 && /^[^@\s,;:<>()[\]"\\]+@[a-z0-9-]+(\.[a-z0-9-]+)+$/.test(e) && !/^\.|\.\.|\.@/.test(e) ? e : "";
}

type Call = { ok: boolean; status: number; json: Record<string, unknown> | null; text: string };

async function call(io: Io, base: string, path: string, method: string, body?: unknown, headers?: Record<string, string>): Promise<Call> {
  for (let attempt = 0; attempt < 2; attempt++) {
    const ctl = new AbortController();
    const fuse = setTimeout(() => ctl.abort(), STEP_MS);
    let out: Call;
    try {
      const r = await io.f(base + path, {
        method,
        headers: { "Content-Type": "application/json", Accept: "application/json", ...(headers || {}) },
        body: body === undefined ? undefined : JSON.stringify(body),
        signal: ctl.signal,
      });
      const text = await r.text().catch(() => "");
      let json: Record<string, unknown> | null = null;
      try { json = text ? JSON.parse(text) : null; } catch { json = null; }
      out = { ok: r.ok, status: r.status, json, text: text.slice(0, 300) };
    } catch (e) {
      out = { ok: false, status: 0, json: null, text: e instanceof Error ? e.message : String(e) };
    } finally {
      clearTimeout(fuse);
    }
    if (out.status !== 429 || attempt === 1) return out;
    await io.sleep(RETRY_MS);
  }
  return { ok: false, status: 0, json: null, text: "unreachable" };
}

const resend = (io: Io, path: string, method: string, body?: unknown) =>
  call(io, API, path, method, body, { Authorization: "Bearer " + (process.env.RESEND_API_KEY || "") });

/** The words a founder reads when a call fails. */
function why(c: Call): string {
  if (c.status === 401 || c.status === 403) return "the Resend key can only send emails: give it Full access (" + c.status + ")";
  if (c.status === 0) return "unreachable";
  const msg = c.json && typeof c.json.message === "string" ? ": " + c.json.message.slice(0, 120) : "";
  return String(c.status) + msg;
}

/**
 * The segment ids and the properties, made the first time and kept in the
 * store under the key's own hash (a new Resend account, a new key, starts
 * fresh). A segment or property Travis already made by the same name is
 * used, never a second copy.
 *
 * v2 (10 Dec 2026): the previous key, `resend:list:<hash>`, cached ids for
 * Other and Started Premium. Those segments are being deleted, and Resend
 * refuses a contact create that names a deleted segment — so the whole add
 * fails. This key is never that cache. A hash that still carries a retired
 * segment field is not trusted either (ensureList looks the two live
 * segments up by name and writes only those).
 */
function listKey(): string {
  return "resend:list:v2:" + createHash("sha256").update(process.env.RESEND_API_KEY || "").digest("hex").slice(0, 12);
}

function hashOf(raw: unknown): Record<string, string> {
  const out: Record<string, string> = {};
  if (Array.isArray(raw)) for (let i = 0; i + 1 < raw.length; i += 2) out[String(raw[i])] = String(raw[i + 1]);
  else if (raw && typeof raw === "object") for (const [k, v] of Object.entries(raw as Record<string, unknown>)) out[k] = String(v);
  return out;
}

type Segs = Record<SegmentKey, string>;
const SEG_KEYS = Object.keys(SEGMENTS) as SegmentKey[];

async function listAll(io: Io, path: string): Promise<{ ok: true; rows: Record<string, unknown>[] } | { ok: false; c: Call }> {
  const rows: Record<string, unknown>[] = [];
  let after = "";
  for (let page = 0; page < 10; page++) {
    const c = await resend(io, path + "?limit=100" + (after ? "&after=" + encodeURIComponent(after) : ""), "GET");
    if (!c.ok || !c.json) return { ok: false, c };
    const data = Array.isArray(c.json.data) ? (c.json.data as Record<string, unknown>[]) : [];
    rows.push(...data);
    if (!c.json.has_more || !data.length) break;
    after = String(data[data.length - 1].id || "");
    if (!after) break;
  }
  return { ok: true, rows };
}

const LIST_LOCK = "resend:listlock";

export async function ensureList(io: Io = realIo()): Promise<{ ok: true; segs: Segs } | { ok: false; detail: string; status: number }> {
  const key = listKey();
  let have: Record<string, string> = {};
  try { have = hashOf(await io.kv(["HGETALL", key])); } catch { have = {}; }
  // A field for a segment this build does not file into (Other, Started
  // Premium, General, or anything else) means the cache is from before the
  // two-segment list. Using it would send a deleted id and Resend would
  // refuse the contact. Look the live two up by name instead.
  const retiredCached = Object.keys(have).some((k) => k.startsWith("seg:") && !(k.slice(4) in SEGMENTS));
  if (!retiredCached && SEG_KEYS.every((k) => have["seg:" + k]) && have.props === "1") {
    return { ok: true, segs: Object.fromEntries(SEG_KEYS.map((k) => [k, have["seg:" + k]])) as Segs };
  }

  // One setter at a time: two first leads at once (or a lead and the daily
  // run) would each make a "Parents". The one that waits is not captured
  // now, and the daily backfill adds it.
  let lock: unknown = null;
  try { lock = await io.kv(["SET", LIST_LOCK, "1", "NX", "EX", 30]); } catch { lock = null; }
  if (lock !== "OK") return { ok: false, detail: "the list is being set up", status: 0 };
  try {
    const segs = await listAll(io, "/segments");
    if (!segs.ok) return { ok: false, detail: "segments " + why(segs.c), status: segs.c.status };
    const byName = new Map(segs.rows.map((s) => [String(s.name || "").toLowerCase(), String(s.id || "")]));
    const found: Partial<Segs> = {};
    for (const k of SEG_KEYS) {
      const name = SEGMENTS[k];
      // The allow-list is the two names above. A retired name here is a
      // bug, and the answer is to add nobody rather than recreate it.
      if (RETIRED_SEGMENTS.has(name.toLowerCase())) return { ok: false, detail: "refusing to create " + name, status: 0 };
      let id = byName.get(name.toLowerCase()) || "";
      if (!id) {
        const made = await resend(io, "/segments", "POST", { name });
        id = made.ok && made.json ? String(made.json.id || "") : "";
        if (!id) return { ok: false, detail: "segment " + name + " " + why(made), status: made.status };
      }
      found[k] = id;
    }

    const props = await listAll(io, "/contact-properties");
    if (!props.ok) return { ok: false, detail: "properties " + why(props.c), status: props.c.status };
    const keys = new Set(props.rows.map((p) => String(p.key || "")));
    for (const p of PROPERTIES) {
      if (keys.has(p)) continue;
      const made = await resend(io, "/contact-properties", "POST", { key: p, type: "string" });
      // 409/422: it exists after all (made a moment ago, or Travis made it)
      if (!made.ok && made.status !== 409 && made.status !== 422) return { ok: false, detail: "property " + p + " " + why(made), status: made.status };
    }

    const fields: (string | number)[] = [];
    for (const k of SEG_KEYS) fields.push("seg:" + k, String(found[k]));
    fields.push("props", "1");
    // Replace the hash, so a retired field (seg:other, seg:plan) cannot
    // survive beside the live ids and keep the cache untrusted.
    try { await io.kv(["DEL", key]); await io.kv(["HSET", key, ...fields]); } catch { /* found again next time */ }
    return { ok: true, segs: found as Segs };
  } finally {
    try { await io.kv(["DEL", LIST_LOCK]); } catch { /* it expires */ }
  }
}

const forgetList = async (io: Io) => { try { await io.kv(["DEL", listKey()]); } catch { /* fine */ } };

export type Contact = { email: string; firstName?: string; role?: unknown; source?: string; plan?: unknown };

/**
 * A post that did not fully reach Resend (a timeout, a 429 twice, a 5xx, a
 * segment not added) waits here, address → what it carried, until the daily
 * run tries it again (in `backfill`). It matters most for a purchase: the
 * phone tells Sona once, and the address is usually already in Resend. An
 * entry is tried on at most RETRY_TRIES daily runs, then dropped (the ledger
 * still has the lead).
 */
export const RETRY = "resend:retry";
export const RETRY_TRIES = 7;
type Owed = Contact & { tries?: number; day?: string };

/** Two posts for one address, as one: paid over trial, the newer word where both say one. */
function merge(c: Contact, was: Contact | null): Contact {
  if (!was) return c;
  const plan = planWord(c.plan) === "paid" || planWord(was.plan) === "paid" ? "paid" : planWord(c.plan) || planWord(was.plan);
  return { email: c.email, firstName: c.firstName || was.firstName || "", role: c.role || was.role || "", source: c.source || was.source || "", plan };
}

async function owed(io: Io, email: string): Promise<{ raw: string; c: Owed } | null> {
  try {
    const raw = await io.kv(["HGET", RETRY, email]);
    return typeof raw === "string" ? { raw, c: JSON.parse(raw) as Owed } : null;
  } catch { return null; }
}

const today = () => new Date().toISOString().slice(0, 10);

/**
 * Owe a post. The entry is read again right before it is written, so a post
 * for the same address that failed in the meantime keeps what it owed. A try
 * counts once a day at most, whatever number of runs that day.
 */
async function owe(io: Io, c: Contact, counted: boolean): Promise<void> {
  try {
    const now = await owed(io, c.email);
    const prev = now ? now.c : null;
    let tries = (prev && Number(prev.tries)) || 0, day = (prev && prev.day) || "";
    if (counted && day !== today()) { tries++; day = today(); }
    if (tries >= RETRY_TRIES) { await io.kv(["HDEL", RETRY, c.email]); return; }
    await io.kv(["HSET", RETRY, c.email, JSON.stringify({ ...merge(c, prev), tries, day })]);
  } catch { /* the ledger still has the lead */ }
}

// Deletes the owed entry only if it is still the one this post read and
// carried: one owed meanwhile by another post stays.
const PAY = "if redis.call('HGET', KEYS[1], ARGV[1]) == ARGV[2] then return redis.call('HDEL', KEYS[1], ARGV[1]) end return 0";

/** A contact Resend holds: the plan (if any), unsubscribed (only ever true), the segments, paced. */
async function topUp(io: Io, email: string, plan: Plan, off: boolean, segIds: string[], getFirst: boolean): Promise<{ ok: boolean; status: number; notes: string[] }> {
  const at = "/contacts/" + encodeURIComponent(email);
  const patch = { ...(plan ? { properties: { plan } } : {}), ...(off ? { unsubscribed: true } : {}) };
  let status = 200;
  // Resend's two requests a second are the whole account's: the create has
  // just gone, so every call here waits its turn
  if (Object.keys(patch).length || getFirst) {
    await io.sleep(550);
    const there = Object.keys(patch).length ? await resend(io, at, "PATCH", patch) : await resend(io, at, "GET");
    if (!there.ok) return { ok: false, status: there.status, notes: [] };
    status = there.status;
  }
  const notes: string[] = [];
  for (const id of segIds) {
    await io.sleep(550);
    const s = await resend(io, at + "/segments/" + encodeURIComponent(id), "POST");
    if (!s.ok && s.status !== 409 && s.status !== 422) notes.push("segment " + why(s));
  }
  return { ok: true, status, notes };
}

/**
 * One grown-up into Resend: made as a contact in their segment(s), or, when
 * Resend already has them, given the plan (if any) and the segment(s). It
 * never re-subscribes anyone: `unsubscribed` is only ever set to true, and
 * only when Sona's own list says so. Counts as ok once Resend holds the
 * address; anything that did not fully land is owed (RETRY).
 */
export async function upsertContact(c: Contact, io: Io = realIo()): Promise<ListResult> {
  return upsertWith(c, io, false);
}

async function upsertWith(c: Contact, io: Io, retrying: boolean): Promise<ListResult> {
  if (!contactsConfigured()) return { ok: false, status: 0, detail: "not configured" };
  const email = cleanEmail(c.email);
  if (!email) return { ok: false, status: 0, detail: "not an address" };
  // whatever an earlier post for this address still owes goes with this one,
  // so a success here never drops a purchase it did not carry
  const was = await owed(io, email);
  const all = merge({ ...c, email }, was ? was.c : null);
  const r = await upsertOnce(all, io);
  if (r.full || r.refused) {
    if (was) { try { await io.kv(["EVAL", PAY, 1, RETRY, email, was.raw]); } catch { /* paid again, harmlessly */ } }
  } else {
    // A try is a day Resend itself was asked and did not take it: not a key
    // that can only send or a busy account (the same for every entry), and
    // not Sona's own store or setup lock.
    const counted = retrying && !r.local && r.status !== 401 && r.status !== 403 && r.status !== 429;
    await owe(io, all, counted);
  }
  return { ok: r.ok, status: r.status, detail: r.detail };
}

async function upsertOnce(c: Contact & { email: string }, io: Io): Promise<ListResult & { full: boolean; refused?: boolean; local?: boolean }> {
  const email = c.email;
  const role = roleOf(c.role), plan = planWord(c.plan);
  const source = typeof c.source === "string" ? c.source.slice(0, 40) : "";
  // only a clinician's own name travels (the lead route already blanks the rest)
  const firstName = role === "slp" && typeof c.firstName === "string" ? c.firstName.trim().slice(0, 60) : "";

  let off: boolean | null = null;
  try { off = await suppressed(email, io.kv); } catch { off = null; }
  // the store didn't answer: never add someone as subscribed on a guess
  if (off === null) return { ok: false, full: false, local: true, status: 0, detail: "store did not answer" };

  const list = await ensureList(io);
  if (!list.ok) return { ok: false, full: false, local: list.detail === "the list is being set up", status: list.status, detail: list.detail };
  // One segment: Speech therapists, or Parents. "other" and any unknown
  // role are Parents. The plan property is saved below; it is not a segment.
  const segId = list.segs[segmentKey(role)];
  if (!segId) return { ok: false, full: false, local: true, status: 0, detail: "no segment" };
  const segIds = [segId];

  const made = await resend(io, "/contacts", "POST", {
    email,
    ...(firstName ? { first_name: firstName } : {}),
    ...(off ? { unsubscribed: true } : {}),
    properties: { role, ...(source ? { source } : {}), ...(plan ? { plan } : {}) },
    segments: segIds.map((id) => ({ id })),
  });
  if (made.ok) {
    // If Resend answers a known address with a success too, it may have kept
    // the old contact as it was: what matters most (a purchase, or that they
    // left) is given to it again. Both are safe to repeat.
    let notes: string[] = [];
    if (plan || off) {
      const t = await topUp(io, email, plan, off, segIds, false);
      notes = t.ok ? t.notes : ["update " + why({ ok: false, status: t.status, json: null, text: "" })];
    }
    try { await io.kv(["SADD", SYNCED, email]); } catch { /* the backfill re-adds harmlessly */ }
    return { ok: true, full: !notes.length, status: made.status, detail: notes.length ? "added (" + notes.join(", ") + ")" : "added" };
  }
  if (made.status === 401 || made.status === 403 || made.status === 0 || made.status === 429 || made.status >= 500) {
    return { ok: false, full: false, status: made.status, detail: "contact " + why(made) };
  }

  // Resend refused to make it: most likely it already has this address. Give
  // it what is new (the plan; unsubscribed only ever true), then the segments.
  const t = await topUp(io, email, plan, off, segIds, true);
  if (!t.ok) {
    // Not there either (a definite 404): the refusal was something else,
    // perhaps a segment Travis deleted, so look the segments up again next
    // time. A slow or busy Resend says nothing about the segments.
    // A refusal about the address itself, then "no such contact", is for
    // good (an address Resend will not take): it is not owed. Any other
    // refusal (a stale segment) is tried again with the segments looked up.
    if (t.status === 404) await forgetList(io);
    const msg = made.json && typeof made.json.message === "string" ? made.json.message : "";
    const refused = t.status === 404 && /email/i.test(msg);
    const what = t.status === 404 ? "contact " + why(made) : "update " + why({ ok: false, status: t.status, json: null, text: "" });
    return { ok: false, full: false, refused, status: t.status === 404 ? made.status : t.status, detail: what };
  }
  try { await io.kv(["SADD", SYNCED, email]); } catch { /* fine */ }
  return { ok: true, full: !t.notes.length, status: t.status, detail: t.notes.length ? "updated (" + t.notes.join(", ") + ")" : "updated" };
}

/** Unsubscribes Sona's link could not hand Resend: paid first on the daily run. */
export const UNSUB_OWED = "resend:unsubowed";

/**
 * Sona's own unsubscribe link: the contact is unsubscribed in Resend at once
 * (and the plain mailbox's contact, another spelling of the same Gmail
 * inbox), so a broadcast Travis sends from Resend skips them. A contact
 * Resend does not have yet (404) is fine: it will be made unsubscribed. The
 * address is owed first and paid on success, so a Resend that does not
 * answer, or a function cut off mid-call, leaves it for the daily run.
 */
export async function markUnsubscribed(raw: string, io: Io = realIo()): Promise<boolean> {
  const email = cleanEmail(raw);
  if (!email || !contactsConfigured()) return false;
  try { await io.kv(["SADD", UNSUB_OWED, email]); } catch { /* the daily check still finds them */ }
  const box = mailbox(email);
  let done = true;
  for (const e of box === email ? [email] : [email, box]) {
    const r = await resend(io, "/contacts/" + encodeURIComponent(e), "PATCH", { unsubscribed: true });
    if (!r.ok && r.status !== 404) done = false;
  }
  if (done) { try { await io.kv(["SREM", UNSUB_OWED, email]); } catch { /* paid again, harmlessly */ } }
  return done;
}

/**
 * SADD to `email:unsub`: the address and, unless `exact`, its plain mailbox.
 * The number added, or null when the store did not take it.
 */
async function addUnsub(io: Io, email: string, exact = false): Promise<number | null> {
  const box = mailbox(email);
  let r: unknown;
  try { r = await io.kv(box === email || exact ? ["SADD", "email:unsub", email] : ["SADD", "email:unsub", email, box]); } catch { r = undefined; }
  return typeof r === "number" ? r : null;
}

// The daily list sync can be partway through its pages. Check the contact
// again immediately before a clinician welcome, including a plain mailbox
// with an alias. An unavailable or ambiguous response blocks the series.
export async function contactSuppressed(email: string, io: Io = realIo()): Promise<boolean | null> {
  if (!cleanEmail(email) || !contactsConfigured()) return null;
  const local = await suppressed(email, io.kv);
  if (local !== false) return local;
  for (const address of new Set([email, mailbox(email)])) {
    const r = await resend(io, "/contacts/" + encodeURIComponent(address), "GET");
    if (r.status === 404) continue;
    if (!r.ok || typeof r.json?.unsubscribed !== "boolean") return null;
    if (r.json.unsubscribed) {
      await addUnsub(io, email);
      return true;
    }
  }
  return suppressed(email, io.kv);
}

/** Where the daily check stopped, so the next one carries on from there. */
export const RECONCILE_AT = "resend:reconcile:after";

/**
 * THE DAILY CHECK, BOTH WAYS. Every Resend contact is read:
 *  - one who unsubscribed in Resend (a broadcast's link) joins `email:unsub`,
 *    with the plain mailbox, so Sona's own emails stop for them too;
 *  - one still subscribed whom Sona's list says has left (Kit's leavers,
 *    another spelling of the same Gmail inbox) is unsubscribed in Resend.
 * A run that runs out of time keeps its place (RECONCILE_AT), and the next
 * carries on from it; a whole pass starts again from the top.
 */
export async function reconcileUnsubscribes(io: Io = realIo(), deadline = Infinity, maxPages = 50):
  Promise<{ ok: boolean; added: number; stopped: number; detail: string }> {
  const out = { ok: false, added: 0, stopped: 0, detail: "" };
  if (!contactsConfigured()) { out.detail = "not configured"; return out; }
  let gone: Set<string>;
  try {
    const m = await io.kv(["SMEMBERS", "email:unsub"]);
    if (!Array.isArray(m)) { out.detail = "store did not answer"; return out; }
    gone = new Set(m.map((e) => String(e).toLowerCase()));
  } catch { out.detail = "store did not answer"; return out; }
  let after = "";
  try { const v = await io.kv(["GET", RECONCILE_AT]); after = typeof v === "string" ? v : ""; } catch { after = ""; }
  const resumed = !!after;
  const keep = async (at: string) => { try { await io.kv(at ? ["SET", RECONCILE_AT, at, "EX", 7 * 86400] : ["DEL", RECONCILE_AT]); } catch { /* starts at the top */ } };
  for (let page = 0; page < maxPages; page++) {
    // the account's two requests a second are shared with every email
    if (page) await io.sleep(550);
    if (Date.now() > deadline) { await keep(after); out.ok = true; out.detail = "stopped for time after " + page + " pages"; return out; }
    const c = await resend(io, "/contacts?limit=100" + (after ? "&after=" + encodeURIComponent(after) : ""), "GET");
    if (!c.ok || !c.json) {
      // a kept place Resend no longer knows (that contact was deleted): from the top next time
      if (resumed && page === 0 && c.status >= 400 && c.status < 500 && c.status !== 429) await keep("");
      out.detail = "contacts " + why(c); return out;
    }
    const data = Array.isArray(c.json.data) ? (c.json.data as Record<string, unknown>[]) : [];
    for (const row of data) {
      const email = cleanEmail(row.email);
      if (!email) continue;
      if (row.unsubscribed === true) {
        const n = await addUnsub(io, email);
        if (n === null) { out.detail = "store did not take an unsubscribe"; return out; }
        out.added += n;
        gone.add(email); gone.add(mailbox(email));
      } else if (gone.has(email) || gone.has(mailbox(email))) {
        // out of time mid-page: this page again next time
        if (Date.now() > deadline) { await keep(after); out.ok = true; out.detail = "stopped for time"; return out; }
        await io.sleep(550);
        const id = typeof row.id === "string" && row.id ? row.id : email;
        const r = await resend(io, "/contacts/" + encodeURIComponent(id), "PATCH", { unsubscribed: true });
        if (r.ok) out.stopped++;
      }
    }
    const next = data.length ? String(data[data.length - 1].id || "") : "";
    if (!c.json.has_more || !next) { await keep(""); out.ok = true; out.detail = "done"; return out; }
    after = next;
  }
  await keep(after);
  out.ok = true; out.detail = "stopped after " + maxPages + " pages; carries on tomorrow";
  return out;
}

/**
 * KIT'S LEAVERS, EVERY DAY WHILE KIT IS OPEN (16 Oct 2026). Kit is being
 * closed, and until it is, an old Kit email's unsubscribe link still works,
 * so while KIT_API_KEY is set each daily run copies every subscriber Kit
 * lists as having left into `email:unsub` (adding is safe to repeat). The
 * first complete copy (`resend:kitunsub`) opens the backfill. "Complete"
 * means all three statuses answered in full and the store took every
 * address: a spam complaint missed here would be emailed by the next
 * broadcast.
 */
// "inactive" is not one of them: in Kit it is someone who never confirmed,
// not someone who left, and `email:unsub` also stops the weekly report a
// parent asked Sona for.
export const KIT_GONE = ["cancelled", "bounced", "complained"] as const;

export async function importKit(io: Io = realIo(), deadline = Infinity): Promise<{ ok: boolean; added: number; detail: string }> {
  const key = (process.env.KIT_API_KEY || "").trim();
  if (!key) return { ok: false, added: 0, detail: "no KIT_API_KEY" };
  let added = 0;
  for (const status of KIT_GONE) {
    let after = "", complete = false;
    for (let page = 0; page < 50; page++) {
      if (page) await io.sleep(300);
      if (Date.now() > deadline) return { ok: false, added, detail: "Kit: stopped for time (" + status + "), tried again tomorrow" };
      const c = await call(io, KIT_API, "/subscribers?status=" + status + "&per_page=1000" + (after ? "&after=" + encodeURIComponent(after) : ""), "GET",
        undefined, { "X-Kit-Api-Key": key });
      if (!c.ok || !c.json || !Array.isArray(c.json.subscribers)) return { ok: false, added, detail: "Kit did not answer: " + status + " " + why(c) };
      for (const s of c.json.subscribers as Record<string, unknown>[]) {
        // a filtered answer is every subscriber in that status; one Kit says
        // is still active is left alone
        if (s.state === "active") continue;
        const email = cleanEmail(s.email_address);
        if (!email) continue;
        // A bounce is a mailbox that does not exist, not a person who left:
        // "john+sona@" bouncing says nothing of "john@", so only the exact
        // address. Someone who unsubscribed or complained left from that
        // inbox, whatever its spelling.
        const n = await addUnsub(io, email, status === "bounced");
        if (n === null) return { ok: false, added, detail: "the store did not take Kit's " + status };
        added += n;
      }
      const p = c.json.pagination as { has_next_page?: boolean; end_cursor?: string } | undefined;
      if (!p || !p.has_next_page || !p.end_cursor) { complete = true; break; }
      after = p.end_cursor;
    }
    if (!complete) return { ok: false, added, detail: "Kit: more than 50 pages of " + status };
  }
  let saved: unknown;
  try { saved = await io.kv(["SET", KIT_DONE, JSON.stringify({ at: new Date().toISOString(), added })]); } catch { saved = undefined; }
  if (saved !== "OK") return { ok: false, added, detail: "the store did not keep done; tried again tomorrow" };
  return { ok: true, added, detail: "done" };
}

/**
 * Everyone Sona already holds: every lead the ledger kept and every
 * clinician account (an account wins: whoever holds one is a clinician,
 * with their own name). One address's rows are read together, newest
 * first: the newest role and source that say anything, and a purchase from
 * any of them (paid over trial).
 */
export async function everyone(): Promise<Contact[]> {
  const by = new Map<string, Contact>();
  for (const l of await readLeads()) {
    const email = cleanEmail(l.email);
    if (!email) continue;
    const was = by.get(email);
    const plan = planWord(l.plan);
    if (!was) {
      by.set(email, { email, firstName: l.role === "slp" ? String(l.first_name || "") : "", role: l.role ? roleOf(l.role) : "",
        source: String(l.source || ""), plan });
      continue;
    }
    if (!was.role && l.role) { was.role = roleOf(l.role); if (l.role === "slp" && !was.firstName) was.firstName = String(l.first_name || ""); }
    if (!was.source && l.source) was.source = String(l.source);
    if (plan === "paid" || (plan && !was.plan)) was.plan = plan;
  }
  for (const c of await readClinicians()) {
    const email = cleanEmail(c.email);
    if (!email) continue;
    const was = by.get(email);
    by.set(email, { email, firstName: c.name, role: "slp", source: was?.source || "slp-signup", plan: was?.plan || "" });
  }
  return [...by.values()];
}

/**
 * THE DAILY RUN, PART ONE (/api/cron/nurture, before the emails go out):
 * the unsubscribes Sona's link still owes Resend, Kit's leavers while Kit is
 * open, then the check both ways, so a broadcast's unsubscribe stops today's
 * welcome emails and reports.
 */
export async function syncUnsubscribes(opts: { deadline?: number } = {}, io: Io = realIo()):
  Promise<{ ok: boolean; owed: number; kit: string; unsub: string; added: number; stopped: number }> {
  const out = { ok: false, owed: 0, kit: "", unsub: "", added: 0, stopped: 0 };
  if (!contactsConfigured()) { out.unsub = "not configured"; return out; }
  const deadline = opts.deadline ?? Date.now() + 45000;
  let owed: string[] = [];
  try { const m = await io.kv(["SMEMBERS", UNSUB_OWED]); if (Array.isArray(m)) owed = m.map(String); } catch { owed = []; }
  for (const e of owed.slice(0, 50)) {
    if (Date.now() > deadline) break;
    if (await markUnsubscribed(e, io)) out.owed++;
    await io.sleep(550);
  }
  if ((process.env.KIT_API_KEY || "").trim()) {
    const k = await importKit(io, deadline);
    out.kit = k.ok ? "copied " + k.added + " new" : k.detail;
  } else {
    let done = false;
    try { done = !!(await io.kv(["GET", KIT_DONE])); } catch { done = false; }
    out.kit = done ? "Kit closed (its leavers were copied)" : "no KIT_API_KEY: the older emails wait";
  }
  const u = await reconcileUnsubscribes(io, deadline);
  out.unsub = u.detail; out.added = u.added; out.stopped = u.stopped; out.ok = u.ok;
  return out;
}

/**
 * THE DAILY RUN, PART TWO (after the emails, with the time left). First the
 * posts that did not fully land (RETRY: new sign-ups and purchases, which
 * /api/lead would have added anyway). Then anyone Resend still has in the
 * old Other segment is added to Parents (moveOtherIntoParents): the backfill
 * of new addresses skips anyone already in `resend:synced`, and that is
 * exactly the people who would be left in no segment once Other is deleted.
 * It does not recreate Other, it does not take them out of it (Travis
 * deletes the segment), and it never changes whether they unsubscribed.
 * Then a batch of the addresses Sona already held and Resend does not have
 * yet. That part waits until
 * Kit's leavers are in: without KIT_API_KEY it waits for good, because
 * putting someone who left Kit back on a list is the one mistake here that
 * cannot be taken back. A clinician's account is never rewritten here (a
 * daily run racing their own edit could put an old copy back): the leads
 * page reads SYNCED.
 */
export async function backfill(opts: { deadline?: number; batch?: number; people?: () => Promise<Contact[]> } = {}, io: Io = realIo()):
  Promise<{ ok: boolean; retried: number; added: number; left: number; detail: string }> {
  const out = { ok: false, retried: 0, added: 0, left: 0, detail: "" };
  if (!contactsConfigured()) { out.detail = "not configured"; return out; }
  const deadline = opts.deadline ?? Date.now() + 30000;
  const batch = opts.batch ?? 150;
  const stop = (r: ListResult) => r.status === 401 || r.status === 403 || r.status === 429;

  // the owed posts: their own budget (purchases first), so a few that will
  // not land can never crowd out the older addresses
  let owedAll: Record<string, string> = {};
  try { owedAll = hashOf(await io.kv(["HGETALL", RETRY])); } catch { owedAll = {}; }
  const queue = Object.entries(owedAll).map(([email, raw]) => {
    let c: Owed;
    try { c = { ...(JSON.parse(raw) as Owed), email }; } catch { c = { email }; }
    return c;
  }).sort((a, b) => (planWord(b.plan) ? 1 : 0) - (planWord(a.plan) ? 1 : 0));
  let retries = 0;
  for (const c of queue) {
    if (retries >= 50 || Date.now() > deadline) break;
    retries++;
    const r = await upsertWith(c, io, true);
    if (r.ok) out.retried++;
    else if (stop(r)) { out.detail = r.detail; out.ok = true; return out; }
    await io.sleep(600);
  }

  // Other's members, before the older-address batch. A send-only key stops
  // here, the same as a purchase: nothing below would land either.
  const moved = await moveOtherIntoParents(io, { deadline });
  if (!moved.ok && (moved.status === 401 || moved.status === 403 || moved.status === 429)) {
    out.detail = moved.detail; out.ok = true; return out;
  }
  let tried = 0;

  let kitDone = false;
  try { kitDone = !!(await io.kv(["GET", KIT_DONE])); } catch { kitDone = false; }
  if (!kitDone) { out.ok = true; out.detail = "the older emails wait for Kit's unsubscribes"; return out; }

  let have: Set<string>;
  try {
    const m = await io.kv(["SMEMBERS", SYNCED]);
    if (!Array.isArray(m)) { out.detail = "store did not answer"; return out; }
    have = new Set(m.map(String));
  } catch { out.detail = "store did not answer"; return out; }
  const todo = (await (opts.people || everyone)()).filter((p) => !have.has(cleanEmail(p.email)));
  for (const p of todo) {
    if (tried >= batch || Date.now() > deadline) break;
    tried++;
    const r = await upsertContact(p, io);
    if (r.ok) out.added++;
    else if (stop(r)) { out.detail = r.detail; break; }
    await io.sleep(600);
  }
  out.left = todo.length - out.added;
  out.ok = true;
  if (!out.detail) out.detail = "done";
  return out;
}

/**
 * Anyone Resend still has in Other, onto Parents. One pass, paced, a little
 * of the daily run at a time: the place it stopped is OTHER_MOVE, and
 * "done" once Other is gone or its last contact has been added. Adding
 * them to Parents is the whole change. Nothing is read off the contact
 * except the address, and nothing is written but the segment, so a person
 * who unsubscribed stays unsubscribed.
 *
 * Started Premium is not moved. The old filing put every one of those
 * contacts in Parents or Speech therapists as well, so deleting that
 * segment does not leave them out. General was never a segment this code
 * filed anyone into.
 */
export async function moveOtherIntoParents(io: Io = realIo(), opts: { deadline?: number; cap?: number } = {}):
  Promise<{ ok: boolean; status: number; moved: number; detail: string }> {
  const out = { ok: false, status: 0, moved: 0, detail: "" };
  if (!contactsConfigured()) { out.detail = "not configured"; return out; }
  const deadline = opts.deadline ?? Date.now() + 20000;
  const cap = opts.cap ?? 40;
  let mark = "";
  try { const v = await io.kv(["GET", OTHER_MOVE]); mark = typeof v === "string" ? v : ""; } catch { mark = ""; }
  if (mark === "done") { out.ok = true; out.detail = "done"; return out; }
  const keep = async (at: string) => { try { await io.kv(["SET", OTHER_MOVE, at]); } catch { /* continues from the same place */ } };
  if (Date.now() > deadline) { out.ok = true; out.detail = "stopped for time"; return out; }

  const list = await ensureList(io);
  if (!list.ok) { out.status = list.status; out.detail = list.detail; return out; }
  const parents = list.segs.parent;
  if (!parents) { out.detail = "no segment"; return out; }

  // Read the names. Never create Other: if Travis has already deleted it,
  // there is nothing to move.
  const segs = await listAll(io, "/segments");
  if (!segs.ok) { out.status = segs.c.status; out.detail = "segments " + why(segs.c); return out; }
  const other = segs.rows.find((s) => String(s.name || "").toLowerCase() === "other");
  const otherId = other && String(other.id || "");
  if (!otherId) { await keep("done"); out.ok = true; out.detail = "Other is already gone"; return out; }

  let after = mark;
  for (let page = 0; page < 20; page++) {
    if (out.moved >= cap || Date.now() > deadline) { await keep(after); out.ok = true; out.detail = "continues tomorrow"; return out; }
    const path = "/segments/" + encodeURIComponent(otherId) + "/contacts?limit=100" + (after ? "&after=" + encodeURIComponent(after) : "");
    const c = await resend(io, path, "GET");
    if (!c.ok || !c.json) { await keep(after); out.status = c.status; out.detail = "contacts " + why(c); return out; }
    const data = Array.isArray(c.json.data) ? (c.json.data as Record<string, unknown>[]) : [];
    if (!data.length) { await keep("done"); out.ok = true; out.detail = "done"; return out; }
    for (const row of data) {
      if (out.moved >= cap || Date.now() > deadline) { await keep(after); out.ok = true; out.detail = "continues tomorrow"; return out; }
      const email = cleanEmail(row.email);
      const id = String(row.id || "");
      if (!email) { if (id) after = id; continue; }
      await io.sleep(550);
      const s = await resend(io, "/contacts/" + encodeURIComponent(email) + "/segments/" + encodeURIComponent(parents), "POST");
      // 409/422: already in Parents. 404: Resend no longer has this contact.
      // Either way the move is finished for them. Any other refusal stops
      // here, and tomorrow starts at this same contact.
      if (!s.ok && s.status !== 409 && s.status !== 422 && s.status !== 404) {
        await keep(after); out.status = s.status; out.detail = "segment " + why(s); return out;
      }
      if (id) after = id;
      out.moved++;
    }
    if (!c.json.has_more) { await keep("done"); out.ok = true; out.detail = "done"; return out; }
  }
  await keep(after);
  out.ok = true; out.detail = "continues tomorrow";
  return out;
}
