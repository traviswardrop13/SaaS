import crypto from "node:crypto";
import { APP_READY, LAUNCH_NOTE } from "@/lib/launch";
import { mailConfigured, sendMail } from "@/lib/mail";
import { APP_HOST } from "@/lib/site";

/**
 * Magic-link auth for the SLP master account — the app's first real login.
 *
 * Flow: request a link (email) → we store a single-use token hash in KV and email
 * the link → verify the token → issue a signed, httpOnly session cookie.
 *
 * No passwords. Accounts + tokens live in the same KV store the roster uses, so
 * SLP accounts require KV to be configured (kvConfigured()).
 */

// Stable HMAC secret for sessions. Prefer a dedicated secret; fall back to the KV
// token (already a stable per-deploy secret) so this works without extra setup
// on a preview or a laptop.
const SECRET = () =>
  process.env.SLP_AUTH_SECRET ||
  process.env.KV_REST_API_TOKEN ||
  process.env.UPSTASH_REDIS_REST_TOKEN ||
  "sona-dev-insecure-secret";

/**
 * THE SECRETS A SIGNATURE MAY STILL BE VERIFIED AGAINST, newest first.
 *
 * Adding SLP_AUTH_SECRET CHANGES the key everything was signed with. New
 * signatures are always made with SECRET() — but a family enrolled last month
 * is holding a 400-day ticket signed with the KV token, and their device
 * never asks for a new one. Verify against the new secret alone and every
 * enrolled family stops syncing the moment the secret is set: no homework
 * arrives, no practice reports back, no error anyone would see. The clinician
 * would watch a live caseload go quiet and conclude the families stopped
 * practicing.
 *
 * So verification accepts the legacy secret too, and only verification.
 * Nothing is signed with it, so the window closes by itself as tickets age
 * out, and a forger still cannot mint anything: minting needs SECRET(), which
 * in production is the dedicated secret or nothing at all.
 */
/**
 * Proof that a lead came from our own sign-up route, not a stranger. The
 * auth route forwards every clinician sign-up to /api/lead from the server,
 * so they all arrive from the same few Vercel addresses; a per-address flood
 * limit on /api/lead would lump every clinician together and could turn real
 * sign-ups away. The route signs the email with the server's own secret, and
 * /api/lead lets a correctly signed lead past the limit.
 */
export function leadSig(email: string): string {
  return crypto.createHmac("sha256", SECRET()).update("sona-lead:" + email.trim().toLowerCase()).digest("base64url");
}

function verifySecrets(): string[] {
  const out = [SECRET()];
  const legacy = process.env.KV_REST_API_TOKEN || process.env.UPSTASH_REDIS_REST_TOKEN;
  if (legacy && legacy !== out[0]) out.push(legacy);
  return out;
}

/** True when `body` carries a valid signature from any secret we still honour. */
function sigOk(body: string, sig: string): boolean {
  const given = Buffer.from(sig);
  for (const secret of verifySecrets()) {
    const expected = Buffer.from(crypto.createHmac("sha256", secret).update(body).digest("base64url"));
    if (given.length === expected.length && crypto.timingSafeEqual(given, expected)) return true;
  }
  return false;
}

/**
 * IN PRODUCTION THE SIGNING SECRET MUST BE ITS OWN SECRET. The KV bearer
 * token is shared with every route that talks to the store and with the
 * store's own dashboard; the dev string is public in this file. A session
 * or a ticket signed with either would let anyone who ever saw the KV token
 * mint a clinician's login or a family's enrolment. So on production with no
 * SLP_AUTH_SECRET set, nothing is signed and nothing verifies: every SLP
 * route fails closed until the secret exists. Preview and local keep the
 * fallback, which is what makes the test suites run without setup.
 *
 * Read at call time, not import time, so a suite can flip it.
 */
export function authSecretOk(): boolean {
  return !!process.env.SLP_AUTH_SECRET || process.env.VERCEL_ENV !== "production";
}
function requireAuthSecret(): void {
  if (!authSecretOk()) throw new Error("SLP_AUTH_SECRET is not set: refusing to sign with a shared or dev secret in production");
}

const COOKIE = "slp_session";
export const SESSION_MAX_AGE = 60 * 60 * 24 * 30; // 30 days

export function kvConfigured(): boolean {
  return !!(
    (process.env.KV_REST_API_URL || process.env.UPSTASH_REDIS_REST_URL) &&
    (process.env.KV_REST_API_TOKEN || process.env.UPSTASH_REDIS_REST_TOKEN)
  );
}

export async function kvCmd(cmd: (string | number)[]): Promise<unknown> {
  const url = process.env.KV_REST_API_URL || process.env.UPSTASH_REDIS_REST_URL;
  const tok = process.env.KV_REST_API_TOKEN || process.env.UPSTASH_REDIS_REST_TOKEN;
  if (!url || !tok) return undefined;
  try {
    const r = await fetch(url, {
      method: "POST",
      headers: { Authorization: `Bearer ${tok}`, "Content-Type": "application/json" },
      body: JSON.stringify(cmd),
    });
    if (!r.ok) return undefined;
    const j = (await r.json()) as { result?: unknown };
    return j.result;
  } catch {
    return undefined;
  }
}

const UPDATE_IF_UNCHANGED = `-- slpacct:update
if redis.call("GET", KEYS[1]) == ARGV[1] then
  return redis.call("SET", KEYS[1], ARGV[2])
end
return nil`;

/** Avoid replacing a profile or dashboard opt-in written by another request. */
export async function replaceSlpAccount(
  key: string, previous: string | null, updated: Record<string, unknown>,
): Promise<unknown> {
  const next = JSON.stringify(updated);
  return previous === null
    ? kvCmd(["SET", key, next, "NX"])
    : kvCmd(["EVAL", UPDATE_IF_UNCHANGED, 1, key, previous, next]);
}

/** A clinician-supplied name lands in an HTML email; escape it. */
function esc(s: string): string {
  return String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c] as string));
}

export type ClinicianRole = "slp" | "slpa";
export type ClinicianWorkSetting = "clinic" | "school" | "other";

export function clinicianRole(value: unknown): ClinicianRole | "" {
  return value === "slp" || value === "slpa" ? value : "";
}

/** Keep "other" readable on historical accounts. */
export function clinicianWorkSetting(value: unknown): ClinicianWorkSetting | "" {
  return value === "clinic" || value === "school" || value === "other" ? value : "";
}

export function randomToken(): string {
  return crypto.randomBytes(32).toString("base64url");
}

// The FAMILY KEY — the "password" half of the credential an SLP hands to a
// family (the code is the username half). 8 chars from an unambiguous
// alphabet: long enough that guessing is hopeless at the redeem endpoint's
// rate limits, short enough to read off a clinic handout over the phone.
const KEY_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
export function makeFamilyKey(): string {
  const bytes = crypto.randomBytes(8);
  let k = "";
  for (let i = 0; i < 8; i++) k += KEY_ALPHABET[bytes[i] % KEY_ALPHABET.length];
  return k;
}
export function safeEqualStr(a: string, b: string): boolean {
  const ba = Buffer.from(a);
  const bb = Buffer.from(b);
  if (ba.length !== bb.length) return false;
  return crypto.timingSafeEqual(ba, bb);
}
export function hashToken(t: string): string {
  return crypto.createHash("sha256").update(t).digest("hex");
}

// Role and work setting are optional (Travis, 14 Nov 2026: the sign-up form
// asks for an email only). A link made before then still carries them.
export type FreeDashboardSignup = {
  email: string;
  clinicianRole?: ClinicianRole;
  workSetting?: "clinic" | "school";
  source: string;
  attrib: Record<string, string>;
  /** Share & earn (REFER1): the code of the clinician whose link this was. */
  ref?: string;
};

// Only the hash of the opaque URL token indexes this record. A separate
// signature purpose keeps the pending signup from being used as a session.
const FREE_DASHBOARD_SIGNUP_PREFIX = "free-dashboard:";

export function signFreeDashboardSignup(payload: FreeDashboardSignup): string {
  requireAuthSecret();
  const body = Buffer.from(JSON.stringify(payload)).toString("base64url");
  const sig = crypto.createHmac("sha256", SECRET()).update(FREE_DASHBOARD_SIGNUP_PREFIX + body).digest("base64url");
  return FREE_DASHBOARD_SIGNUP_PREFIX + body + "." + sig;
}

export function readFreeDashboardSignup(stored: string): FreeDashboardSignup | null {
  if (!authSecretOk() || !stored.startsWith(FREE_DASHBOARD_SIGNUP_PREFIX)) return null;
  const [body, sig, extra] = stored.slice(FREE_DASHBOARD_SIGNUP_PREFIX.length).split(".");
  if (!body || !sig || extra !== undefined || !sigOk(FREE_DASHBOARD_SIGNUP_PREFIX + body, sig)) return null;
  try {
    const value = JSON.parse(Buffer.from(body, "base64url").toString()) as FreeDashboardSignup;
    if (!value || typeof value.email !== "string" || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(value.email) ||
        (value.clinicianRole !== undefined && !clinicianRole(value.clinicianRole)) ||
        (value.workSetting !== undefined && value.workSetting !== "clinic" && value.workSetting !== "school") ||
        (value.ref !== undefined && !/^[a-z0-9]{8}$/.test(String(value.ref)))) return null;
    return value;
  } catch {
    return null;
  }
}

export type Session = { email: string; code?: string; iat?: number; exp?: number };

export function signSession(payload: Session): string {
  requireAuthSecret();
  const body = Buffer.from(JSON.stringify(payload)).toString("base64url");
  const sig = crypto.createHmac("sha256", SECRET()).update(body).digest("base64url");
  return body + "." + sig;
}

export function verifySession(token: string | undefined | null): Session | null {
  if (!authSecretOk()) return null;
  if (!token || token.indexOf(".") < 0) return null;
  const [body, sig] = token.split(".");
  if (!body || !sig) return null;
  if (!sigOk(body, sig)) return null;
  try {
    const obj = JSON.parse(Buffer.from(body, "base64url").toString()) as Session & { t?: unknown };
    // Only a SESSION is a session (audit B9, 13 Nov 2026). A family's
    // enrolment ticket is signed with the same secret; set as slp_session it
    // used to pass here with no email, and every route then read and wrote
    // "slpacct:undefined". A tagged payload, or one without an email, is not
    // a clinician.
    if (!obj || typeof obj !== "object" || Array.isArray(obj) || "t" in obj) return null;
    if (typeof obj.email !== "string" || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(obj.email)) return null;
    if (obj.exp && Date.now() > obj.exp) return null;
    return obj;
  } catch {
    return null;
  }
}

/**
 * SESSIONS FROM BEFORE THE INBOX WAS PROVED ARE OVER (audit B3, 13 Nov 2026).
 * Until then a brand-new email typed on the sign-in page was signed in on the
 * spot, so anyone could hold a cookie for a real clinician's address, and a
 * session is stateless: nothing could take it back. The first sign-in by the
 * emailed link writes `slpsessfrom:<email>` (its time, NX: once), and a
 * session issued before that time is refused here. A separate key, so the
 * account record, and the absent `terms` that is a grandfathered clinician's
 * promise, are never rewritten for it. Later sign-ins never move it, so a
 * second device does not log the first one out.
 *
 * No key, or a store that did not answer, leaves the session as it was: a
 * blip never signs a clinician out (the route's own reads still fail closed).
 */
export async function liveSession(s: Session | null): Promise<Session | null> {
  if (!s) return null;
  let from: unknown;
  try { from = await kvCmd(["GET", "slpsessfrom:" + s.email.toLowerCase()]); } catch { return s; }
  const t = typeof from === "string" || typeof from === "number" ? Number(from) : NaN;
  if (Number.isFinite(t) && t > 0 && (Number(s.iat) || 0) < t) return null;
  return s;
}

/**
 * Enrolment ticket — proof that THIS device passed the code+key check at
 * /api/slp/redeem. It is what stands between "knows an SLP's code" and "can
 * write a child into that SLP's roster": the code travels in share links and
 * is derived from the clinician's email stem, so it is close to public, while
 * the family key is rate-limited and capped at the redeem endpoint.
 *
 * Tagged `t: "enrol"` and verified as such, so a clinician's session cookie
 * can never be replayed as a family ticket (or the reverse). Long-lived on
 * purpose — a family keeps syncing progress for months, and the thing that
 * bounds abuse is the redeem endpoint's per-IP limit and per-code cap, not a
 * short expiry that would silently stop a real child's data.
 */
export type Ticket = { t: "enrol"; code: string; exp: number; cid?: string; self?: 1; login?: string };

export function signTicket(code: string, ttlDays = 400, childId = "", opts: { self?: boolean; login?: string } = {}): string {
  requireAuthSecret();
  const payload: Ticket = { t: "enrol", code: String(code || "").toLowerCase(), exp: Date.now() + ttlDays * 86400000 };
  // Bind the ticket to ONE child where we know which one. A ticket proves the
  // device passed this clinician's code+key, which is enough to WRITE its own
  // roster row — but homework is per-child, and a code-only ticket would let
  // any family on a caseload read any other family's assignment. Legacy
  // tickets carry no cid and stay valid; readTicket() reports what it has and
  // the caller decides. See app/api/homework.
  if (childId) payload.cid = String(childId).slice(0, 60);
  // THE CLINICIAN'S OWN PHONE (24 Sep 2026). Minted only when redeem consumed
  // a single-use link that was emailed to the clinician's ACCOUNT address
  // (/api/slp/self), so it proves the inbox, not just the code. It is signed
  // into the ticket rather than stored beside it, so /api/slp/covered can
  // read it from the ticket alone; tickets without it are family tickets,
  // which is every ticket minted before this existed.
  if (opts.self) payload.self = 1;
  // Only a successful family password check supplies this proof. Redeeming
  // the shared caseload code, even with a known child id, cannot create it.
  else if (opts.login) payload.login = opts.login;
  return sealTicket(payload);
}

// A password change may rotate an existing private shelf proof only. Preserve
// the original enrollment, including its exact expiration. A shared link,
// clinician device, unrelated login or expired ticket never gains shelf access.
export function rotateLoginTicket(token: unknown, code: string, oldProof: string, newProof: string): string | undefined {
  if (!oldProof || !newProof || typeof token !== "string" || token.length > 4096 || token.split(".").length !== 2) return;
  const prior = readTicket(token, code);
  if (!prior?.cid || prior.self || !prior.login || !safeEqualStr(prior.login, oldProof)) return;
  return sealTicket({ ...prior, login: newProof });
}

function sealTicket(payload: Ticket): string {
  const body = Buffer.from(JSON.stringify(payload)).toString("base64url");
  const sig = crypto.createHmac("sha256", SECRET()).update(body).digest("base64url");
  return body + "." + sig;
}

/**
 * Verify a ticket and hand back its payload, so a caller can enforce more than
 * "is this a real ticket for this code" — today that means the cid binding.
 * Returns null on any failure; never throws.
 *
 * `ignoreExpiry` (24 Sep 2026) skips ONLY the exp check — signature, tag and
 * code are checked exactly as always. One caller uses it: /api/slp/covered,
 * which is read-only and re-issues the ticket. Without it, a family's
 * coverage froze at day 400 in whatever state it was last in (the device
 * treats a 401 as "change nothing"), so a paying clinician's families could
 * never be told they were covered and a cancelled one's never told they
 * were not. Every route that WRITES (pilot, homework, claim) keeps the expiry.
 */
export function readTicket(token: string | undefined | null, code: string, opts: { ignoreExpiry?: boolean } = {}): Ticket | null {
  if (!authSecretOk()) return null;
  if (!token || token.indexOf(".") < 0) return null;
  const [body, sig] = token.split(".");
  if (!body || !sig) return null;
  if (!sigOk(body, sig)) return null;
  try {
    const t = JSON.parse(Buffer.from(body, "base64url").toString()) as Ticket;
    if (t.t !== "enrol") return null;                        // not a session cookie
    if (!t.exp || (!opts.ignoreExpiry && Date.now() > t.exp)) return null;
    if (!safeEqualStr(String(t.code || ""), String(code || "").toLowerCase())) return null;
    return t;
  } catch {
    return null;
  }
}

/**
 * THE canonical roster key. A clinic code reaches the server in whatever case
 * the caller happened to use: the client uppercases it (`slpJoinCaseload`),
 * account creation slugifies it to lowercase, and tickets are signed and
 * verified lowercased. Redis keys are case-sensitive, so before this existed
 * a family enrolling through the normal link wrote `slp:RACHEL-K4` while the
 * clinician's dashboard read `slp:rachel-k4` — the write succeeded, the ticket
 * verified (because ticket checks normalise), and the roster stayed EMPTY.
 * Silent, and it broke the SLP channel end to end.
 *
 * Every read and every write of a roster goes through here. Nothing should
 * ever build "slp:" + code by hand again.
 */
export function rosterKey(code: string): string {
  return "slp:" + String(code || "").toLowerCase();
}

/**
 * Recover families enrolled while the bug above was live. Their rows sit under
 * the uppercase key and are invisible to the clinician. This merges them into
 * the canonical key and removes the stray, WITHOUT overwriting anything that
 * already exists there — a row written since the fix is the newer truth.
 *
 * Idempotent and cheap: after the first successful heal the legacy key is gone
 * and this costs one EXISTS. Safe to call on every dashboard read, which is
 * exactly where a clinician would otherwise be staring at an empty caseload.
 */
export async function healLegacyRoster(code: string): Promise<number> {
  const canon = rosterKey(code);
  const legacy = "slp:" + String(code || "").toUpperCase();
  if (legacy === canon) return 0;                       // already canonical
  try {
    const flat = await kvCmd(["HGETALL", legacy]);
    if (!Array.isArray(flat) || flat.length === 0) return 0;
    let moved = 0;
    for (let i = 0; i < flat.length; i += 2) {
      const field = String(flat[i]);
      const value = String(flat[i + 1]);
      // HSETNX: never clobber a row the family has already re-written under
      // the correct key since the fix shipped.
      const wrote = await kvCmd(["HSETNX", canon, field, value]);
      if (wrote === 1) moved++;
    }
    await kvCmd(["EXPIRE", canon, 60 * 60 * 24 * 150]);
    await kvCmd(["DEL", legacy]);
    return moved;
  } catch {
    return 0;                                           // never break a read
  }
}

/**
 * Ownership of a child's roster row, for tickets that carry no `cid`.
 *
 * Tickets minted before the binding existed — and, until this shipped, tickets
 * minted TODAY when the caller omitted childId — prove only "this device
 * passed a clinic's code+key". That is enough to write a row; it is NOT enough
 * to choose WHICH row, or one family on a caseload could overwrite another
 * child's name, outcomes and streak.
 *
 * So an unbound ticket binds itself on first use: the child it claims first is
 * the child it may write for, forever. Legitimate families are unaffected (they
 * always send their own id); an attacker with a stolen unbound ticket is
 * confined to whatever it already claimed. New tickets carry `cid` and never
 * reach this path.
 */
export async function ticketOwnsChild(ticket: string, childId: string): Promise<boolean> {
  if (!childId) return false;
  const key = "tktcid:" + hashToken(ticket);
  try {
    const seen = await kvCmd(["GET", key]);
    if (seen) return String(seen) === childId;
    // first use: claim it, and only accept the claim if we won the race
    const won = await kvCmd(["SET", key, childId, "NX", "EX", 60 * 60 * 24 * 400]);
    if (won) return true;
    const now = await kvCmd(["GET", key]);
    return String(now || "") === childId;
  } catch {
    // KV unreachable: fail CLOSED. A roster write that cannot be attributed to
    // a child is exactly the write this function exists to refuse.
    return false;
  }
}

export function verifyTicket(token: string | undefined | null, code: string): boolean {
  return !!readTicket(token, code);
}

export function readSession(req: Request): Session | null {
  const cookie = req.headers.get("cookie") || "";
  const m = cookie.match(/(?:^|;\s*)slp_session=([^;]+)/);
  if (!m) return null;
  return verifySession(decodeURIComponent(m[1]));
}

export function sessionCookie(token: string, maxAgeSec: number): string {
  return `${COOKIE}=${encodeURIComponent(token)}; HttpOnly; Secure; SameSite=Lax; Path=/; Max-Age=${maxAgeSec}`;
}
export function clearCookie(): string {
  return `${COOKIE}=; HttpOnly; Secure; SameSite=Lax; Path=/; Max-Age=0`;
}

/**
 * Send the sign-in link (lib/mail: GoHighLevel, else Resend). Until a sender is set, return the link
 * directly so it can be tested on preview — but never leak it on production.
 */
/**
 * THIS EMAIL IS THE DELIVERY MECHANISM, not a receipt. An SLP signs up from an
 * ad, and this is what arrives — so it says what is behind the link and what to
 * do first, rather than "here is your sign-in link" over a bare button. The
 * name is the one they typed about themselves at sign-up; a child's name has no
 * business in an outbound email and none is available here.
 */
export async function sendMagicEmail(
  email: string,
  link: string,
  name = "",
  opts: { signup?: boolean; code?: string; started?: { name: string; trial: boolean } } = {},
): Promise<{ sent: boolean; devLink: string | null }> {
  // GoHighLevel sends when it is set up, else Resend (lib/mail). Through
  // GoHighLevel, an address whose email is on Do Not Disturb there (an
  // unsubscribe from any Sona email) gets no sign-in link either.
  const from = process.env.RESEND_FROM || "Sona <login@speaksona.com>";
  if (!mailConfigured()) {
    return { sent: false, devLink: process.env.VERCEL_ENV === "production" ? null : link };
  }
  // A SIGN-UP's email (the trial form, or the old free-dashboard form). It
  // says only what is true for anyone who might be reading it.
  const signupIntro = "Open your Sona dashboard to pick Sona games for each session, share the app with families and see who practiced at home. New to Sona? You'll start your free trial first.";
  // AN EXISTING ACCOUNT's email (18 Nov 2026): true whether the dashboard is
  // open or locked; the route adds no Stripe call to tell which.
  const signinIntro = "Here's your link to your Sona dashboard. Every family you send home gets Sona's free version.";
  // A trial started on the website's own checkout (GHLPRO1, 19 Nov 2026): it
  // is already on, so the link only signs them in.
  const startedIntro = opts.started ? (opts.started.trial ? "Your " + opts.started.name + " free trial has started." : opts.started.name + " is on.") + " Open the link to sign in to your dashboard, then add your first family and send them Sona." : "";
  const intro = opts.started ? startedIntro : opts.signup ? signupIntro : signinIntro;
  const firstSteps = !!opts.signup || !!opts.started;
  // The site the link points at (APPHOST1: app.speaksona.com), so a retry is
  // never sent to a domain that no longer serves the dashboard.
  let site = APP_HOST;
  try { site = new URL(link).host || site; } catch {}
  const retryUrl = site + "/slp-login.html";
  // The six-digit code (SLPAPP1, 16 Nov 2026), when the sign-in screen asked
  // for one: typed in the clinicians' app, which a link cannot sign in. It is
  // in the subject too, so a phone's notification shows it.
  const code = /^\d{6}$/.test(opts.code || "") ? String(opts.code) : "";
  const spaced = code ? code.slice(0, 3) + " " + code.slice(3) : "";
  try {
    const r = await sendMail({
        from,
        to: email,
        subject: code ? "Your Sona sign-in code: " + spaced : opts.started ? (opts.started.trial ? "Your " + opts.started.name + " trial has started" : opts.started.name + " is on") : "Your Sona sign-in link",
        html:
          `<div style="font-family:system-ui,Segoe UI,Roboto,sans-serif;font-size:15px;color:#16384f;line-height:1.6;max-width:520px;">` +
          `<p>${name ? "Hi " + esc(name) + "," : "Hi,"}</p>` +
          // 24 Sep 2026: this said "free for you and for every family on
          // your caseload" — the promise the grandfathered clinicians hold.
          // 12 Nov 2026: it said "it's free", which a new clinician's
          // dashboard no longer is (it comes with Sona Pro, after the free
          // trial). The same email goes to every sign-in, so it says only
          // what is true for every clinician.
          `<p>${intro}</p>` +
          (code ? `<p style="margin:18px 0 6px;">Your sign-in code:</p><p style="font-size:30px;font-weight:800;letter-spacing:6px;margin:0 0 6px;">${spaced}</p><p style="color:#6b86a3;font-size:13px;margin:0 0 18px;">Type it on the sign-in screen, in the app or in your browser. Or open the dashboard here:</p>` : "") +
          `<p><a href="${link}" style="display:inline-block;background:#58cc02;color:#fff;font-weight:700;text-decoration:none;padding:14px 26px;border-radius:12px;font-size:16px;">Open my dashboard</a></p>` +
          (firstSteps
            ? `<p style="margin-top:22px;"><b>What to do first</b></p>` +
              `<ol style="padding-left:18px;color:#46627a;">` +
              `<li>Add a child — initials are enough. You pick the sound and the position.</li>` +
              `<li>Send their family the link. They set up in about 30 seconds, on their own phone.</li>` +
              `<li>Come back and see the days they practiced — and copy a line for your progress note.</li>` +
              `</ol>`
            : "") +
          // While the family app is not out (lib/launch.ts), the clinician
          // hears it here, in the email they get anyway (25 Sep 2026).
          (APP_READY ? "" : `<p style="margin-top:22px;"><b>P.S.</b> ${LAUNCH_NOTE.replace(/^Sona/, "The Sona app for families")}</p>`) +
          `<p style="color:#6b86a3;font-size:13px;margin-top:22px;">This ${code ? "code and link expire" : "link expires"} in 15 minutes — if it does, just enter your email again at ${retryUrl} and we'll send a fresh one. If you didn't ask for this, you can ignore it.</p>` +
          `</div>`,
        /**
         * A PLAIN-TEXT PART, because an HTML-only email scores worse with
         * every spam filter that looks — and this message is not a receipt
         * a clinician can shrug off. It IS the dashboard: if it lands in
         * junk, the sign-up we just paid an ad for is worth nothing.
         */
        text:
          (name ? "Hi " + name + ",\n\n" : "Hi,\n\n") +
          intro + "\n\n" +
          (code ? "Your sign-in code: " + spaced + "\nType it on the sign-in screen, in the app or in your browser.\n\n" : "") +
          "Open it here:\n" + link + "\n\n" +
          (firstSteps
            ? "What to do first\n" +
              "1. Add a child - initials are enough. You pick the sound and the position.\n" +
              "2. Send their family the link. They set up in about 30 seconds, on their own phone.\n" +
              "3. Come back and see the days they practiced - and copy a line for your progress note.\n\n"
            : "") +
          (APP_READY ? "" : "P.S. " + LAUNCH_NOTE.replace(/^Sona/, "The Sona app for families") + "\n\n") +
          "This " + (code ? "code and link expire" : "link expires") + " in 15 minutes. If it does, enter your email again at " + retryUrl + " and we'll send a fresh one. If you didn't ask for this, you can ignore it.\n",
    });
    /**
     * SAY WHY, in the server log, when the sender refuses. The usual cause is
     * a sending domain that was never verified, and its symptom is silence:
     * the page says "check your email", the inbox stays empty, and nothing
     * anywhere names the reason. The key is never logged; the rest is the
     * sender's own error text (GoHighLevel's or Resend's).
     */
    if (!r.ok) {
      console.error("[slpAuth] the sender refused the sign-in email:", (String(r.status) + " " + r.detail).trim());
    }
    return { sent: r.ok, devLink: null };
  } catch (e) {
    console.error("[slpAuth] sign-in email threw:", e instanceof Error ? e.message : String(e));
    return { sent: false, devLink: null };
  }
}

/**
 * One send (lib/mail: GoHighLevel when it is set up, else Resend; the name
 * is from when Resend sent everything) for the two emails below, and for the
 * Practice Board's confirmation email (lib/board.ts, 11 Oct 2026).
 * sendMagicEmail keeps its own call on purpose — its wording and its log
 * line are pinned, and it is the sign-in door. `logBody` is false for any
 * email addressed to someone who is not a Sona account holder: the sender's
 * refusal text can quote the recipient, and a parent's address must not land
 * in a server log. Sona keeps no copy of it; GoHighLevel, when it sends,
 * keeps it as a contact, tagged with the email's label.
 */
export async function resendSend(
  msg: { to: string; subject: string; html: string; text: string },
  label: string,
  logBody: boolean,
): Promise<{ sent: boolean; configured: boolean }> {
  const from = process.env.RESEND_FROM || "Sona <login@speaksona.com>";
  if (!mailConfigured()) return { sent: false, configured: false };
  // GoHighLevel when it is set up, else Resend (lib/mail). Through
  // GoHighLevel the address becomes a contact there, tagged with what sent
  // it, so a GHL workflow can leave a transactional address alone
  const r = await sendMail({ from, to: msg.to, subject: msg.subject, html: msg.html, text: msg.text, tags: ["sona-" + label.replace(/[^a-z]+/gi, "-").toLowerCase()] });
  if (!r.ok) {
    console.error("[slpAuth] the sender refused the " + label + ":", logBody ? (String(r.status) + " " + r.detail).trim() : String(r.status));
  }
  return { sent: r.ok, configured: true };
}

/** A clinician's name for a subject line: one line, no control characters, capped. */
function oneLine(s: string, max: number): string {
  return String(s || "").replace(/[\u0000-\u001f\u007f]+/g, " ").replace(/\s+/g, " ").trim().slice(0, max);
}

const BUTTON = "display:inline-block;background:#58cc02;color:#fff;font-weight:700;text-decoration:none;padding:14px 26px;border-radius:12px;font-size:16px;";
const FRAME = "font-family:system-ui,Segoe UI,Roboto,sans-serif;font-size:15px;color:#16384f;line-height:1.6;max-width:520px;";

/**
 * THE PARENT INVITE (24 Sep 2026). In the dashboard's Add-a-child composer a
 * clinician MAY type the parent's email, and Sona sends this ONE email with
 * the family's join link. The address is used for this send and nothing
 * else: the invite route passes it straight here, it is never stored, never
 * logged, never sent to /api/lead or the email list — a parent joins the list only by
 * typing their own email under the consent line on join.html.
 *
 * NO CHILD DATA AT ALL — not even the invite's label. The label is initials a
 * clinician chose so that nobody at a school sends Sona a student's name; an
 * email to an address Sona cannot verify is the last place to put them. The
 * only name in it is the clinician's own, the one they typed about themselves.
 *
 * `covered` adds the Premium line only when the clinician's caseload is
 * covered (paid or grandfathered) — the email promises nothing the redeem
 * route would not then deliver.
 */
export async function sendParentInviteEmail(
  to: string,
  link: string,
  clinicianName: string,
  covered: boolean,
): Promise<{ sent: boolean; error?: string }> {
  const name = oneLine(clinicianName, 80);
  const who = name || "Your child's speech therapist";
  const whoMid = name || "your child's speech therapist";
  const premium = covered ? " Premium is included, on " + whoMid + "." : "";
  const r = await resendSend({
    to,
    subject: who + " invited you to practice with Sona",
    html:
      `<div style="${FRAME}">` +
      `<p>Hi,</p>` +
      `<p>${esc(who)} uses Sona for speech practice at home, and invited your family to join.</p>` +
      `<p><a href="${esc(link)}" style="${BUTTON}">Join on Sona</a></p>` +
      `<p>Sona's free version (daily practice and free games) is free for your family.${esc(premium)}</p>` +
      `<p style="color:#6b86a3;font-size:13px;margin-top:22px;">You're getting this one email because ${esc(whoMid)} asked Sona to send it. We didn't keep your address.</p>` +
      `</div>`,
    // plain text too, for the same reason the sign-in email has one: an
    // HTML-only message scores worse with every spam filter that looks
    text:
      "Hi,\n\n" +
      who + " uses Sona for speech practice at home, and invited your family to join.\n\n" +
      "Join here:\n" + link + "\n\n" +
      "Sona's free version (daily practice and free games) is free for your family." + premium + "\n\n" +
      "You're getting this one email because " + whoMid + " asked Sona to send it. We didn't keep your address.\n",
  }, "parent invite", false);
  if (r.sent) return { sent: true };
  return { sent: false, error: r.configured ? "The email didn't go through. Copy the link and send it yourself." : "Email isn't set up yet. Copy the link and send it yourself." };
}

/**
 * ADD A FAMILY (SLPCLEAN1, 17 Nov 2026; Travis: "a way that they can
 * automatically create a custom login username password for a parent with
 * their email ... that they can automatically and super easily share"). The
 * ONE email /api/slp/family sends: the App Store link, "Open Sona and tap Log
 * in", the username and the password, and the web join link for a family
 * with no iPhone or iPad.
 *
 * THE PASSWORD TRAVELS IN THIS EMAIL. Sona's server keeps only its hash
 * (lib/familyLogin), but the email that carries it sits in the parent's inbox
 * and in GoHighLevel's message history (lib/mail). Travis's accepted
 * trade-off: a login nobody has to copy by hand. The family can change it in
 * Sona's Settings, under Your login, and the clinician can make a new one.
 *
 * Like the parent invite: the address is used for this send and nothing
 * else here, no child data at all (not even the initials), the clinician's
 * own name the only name, the Premium line only while the caseload is
 * covered, and the same tag, so a GoHighLevel workflow treats both alike.
 */
const APP_STORE_URL = "https://apps.apple.com/us/app/sona-speech/id6785755867";
export async function sendFamilyLoginEmail(
  to: string,
  login: { user: string; password: string; link: string },
  clinicianName: string,
  covered: boolean,
): Promise<{ sent: boolean; error?: string }> {
  const name = oneLine(clinicianName, 80);
  const who = name || "Your child's speech therapist";
  const whoMid = name || "your child's speech therapist";
  const premium = covered ? " Premium is included, on " + whoMid + "." : "";
  const cred = "font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-size:18px;letter-spacing:.04em;";
  const r = await resendSend({
    to,
    subject: who + " set up Sona for your family",
    html:
      `<div style="${FRAME}">` +
      `<p>Hi,</p>` +
      `<p>${esc(who)} uses Sona for speech practice at home, and made a Sona login for your family.</p>` +
      `<p><b>1.</b> Get Sona for iPhone or iPad:</p>` +
      `<p><a href="${APP_STORE_URL}" style="${BUTTON}">Get Sona on the App Store</a></p>` +
      `<p><b>2.</b> Open Sona and tap <b>Log in</b>.</p>` +
      `<p><b>3.</b> Type your login:<br>Username: <span style="${cred}">${esc(login.user)}</span><br>Password: <span style="${cred}">${esc(login.password)}</span></p>` +
      `<p>Then say yes to sharing practice with ${esc(whoMid)}, and your child can start today. You can change the password in Sona's Settings, under Your login.</p>` +
      `<p>No iPhone or iPad? <a href="${esc(login.link)}">Start here instead</a>.</p>` +
      `<p>Sona's free version (daily practice and free games) is free for your family.${esc(premium)}</p>` +
      `<p style="color:#6b86a3;font-size:13px;margin-top:22px;">You're getting this one email because ${esc(whoMid)} asked Sona to send it.</p>` +
      `</div>`,
    text:
      "Hi,\n\n" +
      who + " uses Sona for speech practice at home, and made a Sona login for your family.\n\n" +
      "1. Get Sona for iPhone or iPad:\n" + APP_STORE_URL + "\n\n" +
      "2. Open Sona and tap Log in.\n\n" +
      "3. Type your login:\nUsername: " + login.user + "\nPassword: " + login.password + "\n\n" +
      "Then say yes to sharing practice with " + whoMid + ", and your child can start today. You can change the password in Sona's Settings, under Your login.\n\n" +
      "No iPhone or iPad? Start here instead:\n" + login.link + "\n\n" +
      "Sona's free version (daily practice and free games) is free for your family." + premium + "\n\n" +
      "You're getting this one email because " + whoMid + " asked Sona to send it.\n",
  }, "parent invite", false);
  if (r.sent) return { sent: true };
  return { sent: false, error: r.configured ? "The email didn't go through." : "Email isn't set up yet." };
}

/**
 * THE CLINICIAN'S OWN PHONE (24 Sep 2026). A single-use link that turns
 * Premium on for the device it is opened on — theirs — sent ONLY to the
 * account's own address, which is what proves the person asking can read
 * that inbox (a session cookie on a shared clinic computer proves less).
 * Like the sign-in email, with no sender set (lib/mail) the link comes back
 * directly off production so a preview can be tested, and never on
 * production.
 *
 * NEVER "ONE PHONE". Each link works once, but the dashboard sends up to
 * SELF_LINKS_PER_DAY of them (lib/caseload) and nothing retires an earlier
 * phone, so "one phone" would be a limit the server does not keep. The copy
 * says what IS kept — your own phone or tablet, each link once — the same
 * words the dashboard and the Terms use.
 */
export async function sendSelfLinkEmail(
  to: string,
  link: string,
  name = "",
): Promise<{ sent: boolean; devLink: string | null }> {
  const first = oneLine(name, 60);
  const r = await resendSend({
    to,
    subject: "Sona for your own phone or tablet",
    html:
      `<div style="${FRAME}">` +
      `<p>${first ? "Hi " + esc(first) + "," : "Hi,"}</p>` +
      `<p>Here's Sona for your own phone or tablet, with Premium on — every game your families can play.</p>` +
      `<p><a href="${esc(link)}" style="${BUTTON}">Open Sona</a></p>` +
      `<p style="color:#6b86a3;font-size:13px;margin-top:22px;">Open it on your own phone or tablet. Each link works once and expires in 30 days. If you didn't ask for this, you can ignore it.</p>` +
      `</div>`,
    text:
      (first ? "Hi " + first + ",\n\n" : "Hi,\n\n") +
      "Here's Sona for your own phone or tablet, with Premium on - every game your families can play.\n\n" +
      "Open it on your own phone or tablet:\n" + link + "\n\n" +
      "Each link works once and expires in 30 days. If you didn't ask for this, you can ignore it.\n",
  }, "own-phone link email", true);
  if (!r.configured) return { sent: false, devLink: process.env.VERCEL_ENV === "production" ? null : link };
  return { sent: r.sent, devLink: null };
}
