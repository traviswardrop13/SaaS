import crypto from "node:crypto";
import { NextResponse } from "next/server";
import { kvConfigured, readTicket, rosterKey, safeEqualStr } from "@/lib/slpAuth";
import { foreignOrigin } from "@/lib/origin";
import { rateLimit } from "@/lib/rateLimit";
import {
  cleanChildId, cleanToken, goneKey, HASH_TTL, invDataKey, metaKey, readAccount, readInviteData, rosterCommand,
} from "@/lib/roster";
import {
  loginIndexKey, loginKey, readLogin, refField, studioLoginProof, studioSharingEnabled, studioShelfKey,
  type LoginRecord, type LoginRef,
} from "@/lib/familyLogin";
import { readActivity, type StudioActivity } from "@/lib/studio";

export const MAX_SHARED = 8;
const DRAFT_LIFE = 30 * 60 * 1000;
const NO_STORE = { "Cache-Control": "no-store" };

export function studioJson(body: object, status = 200) {
  return NextResponse.json(body, { status, headers: NO_STORE });
}
export function studioError(error: string, status = 400) {
  return studioJson({ ok: false, error }, status);
}
export function unavailable() {
  return studioError("Studio is unavailable right now. Please try again.", 503);
}

// Tickets, drafts and invite references belong in POST bodies only. Never
// put a family identifier in a URL, model request, or error message.
export async function studioBody(req: Request, channel: "slp" | "family"): Promise<Record<string, unknown> | NextResponse> {
  if (process.env.SONA_STUDIO_ENABLED !== "1") return new NextResponse(null, { status: 404, headers: NO_STORE });
  if (!studioSharingEnabled() || !kvConfigured()) return unavailable();
  if (foreignOrigin(req)) return studioError("Open Studio from Sona.", 403);
  if (req.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "application/json") {
    return studioError("Studio needs JSON.", 415);
  }
  const limited = await rateLimit(req, { key: "studio-" + channel, limit: 240, windowSec: 3600, v6prefix: true });
  if (limited) return limited;
  const limit = channel === "slp" ? 65536 : 2048;
  const tooLarge = () => studioError("That request is too large.", 413);
  if (Number(req.headers.get("content-length")) > limit) return tooLarge();
  try {
    const reader = req.body?.getReader();
    if (!reader) return studioError("Invalid request.");
    const chunks: Uint8Array[] = [];
    let bytes = 0;
    for (;;) {
      const part = await reader.read();
      if (part.done) break;
      bytes += part.value.byteLength;
      if (bytes > limit) {
        void reader.cancel().catch(() => {});
        return tooLarge();
      }
      chunks.push(part.value);
    }
    const body = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    if (body && typeof body === "object" && !Array.isArray(body)) {
      // Only manuscript revisions and base64url signed drafts can exceed
      // the guided request limit. A family never posts either payload.
      if (bytes > 32768 && !(body.action === "create" && "original" in body) &&
          !(body.action === "publish" && typeof body.draft === "string")) return tooLarge();
      return body;
    }
  } catch { /* malformed JSON */ }
  return studioError("Invalid request.");
}

export function studioRef({ cid, inv }: Record<string, unknown>): LoginRef | null {
  if (inv === undefined && typeof cid === "string" && cid && cleanChildId(cid) === cid) return { cid };
  if (cid === undefined && typeof inv === "string" && inv && cleanToken(inv) === inv) return { inv };
  return null;
}

export type SharedShelf = { rec: LoginRecord; activities: StudioActivity[]; raw: string; ttl: number };

// Every read checks the clinician and active login. The dashboard also
// needs a current invite or roster row. A family that declines or stops
// sharing progress may still read what was already made for their login.
// Removing that login or clinician revokes access on both sides.
async function loadShelf(rec: LoginRecord, viewer: "clinician" | "family"): Promise<SharedShelf | null> {
  const { owner, code, user, inv, cid } = rec;
  if (!owner || !code || !user || !rec.createdAt || !rec.hash || !!inv === !!cid) return null;
  const [liveOwner, indexed, raw] = await Promise.all([
    rosterCommand(["GET", "slpcode:" + code]),
    rosterCommand(["HGET", loginIndexKey(code), refField(rec)]),
    rosterCommand(["GET", studioShelfKey(code, user)]),
  ]);
  if (liveOwner !== owner || indexed !== user) return null;
  let ttl = HASH_TTL;
  if (viewer === "clinician" && inv) {
    const invite = await readInviteData(code, inv, rosterCommand);
    if (!invite || invite.token !== inv) return null;
    if (!rec.usedAt) ttl = Math.floor((Date.parse(invite.expiresAt) - Date.now()) / 1000);
    if (!Number.isFinite(ttl) || ttl < 1 || ttl > HASH_TTL) return null;
  } else if (viewer === "clinician") {
    const [gone, onRoster, inMeta] = await Promise.all([
      rosterCommand(["HEXISTS", goneKey(code), cid]),
      rosterCommand(["HEXISTS", rosterKey(code), cid]),
      rosterCommand(["HEXISTS", metaKey(code), cid]),
    ]);
    if (gone !== 0 || (onRoster !== 1 && inMeta !== 1)) return null;
  }
  const shelf: SharedShelf = { rec, activities: [], raw: "", ttl };
  if (raw === null) return shelf;
  if (typeof raw !== "string") throw Error("Invalid shelf");
  shelf.raw = raw;
  const saved = JSON.parse(raw);
  // Usernames can be recycled after a login expires.
  if (saved.createdAt !== rec.createdAt) return shelf;
  if (!Array.isArray(saved.activities) || saved.activities.length > MAX_SHARED) throw Error("Invalid shelf");
  for (const value of saved.activities) {
    const activity = readActivity(value);
    if (!activity) throw Error("Invalid activity");
    shelf.activities.push(activity);
  }
  return shelf;
}

export async function clinicianShelf(email: string, ref: LoginRef) {
  const account = await readAccount(email, rosterCommand);
  const code = account.code.toLowerCase();
  if (!code) return null;
  const user = await rosterCommand(["HGET", loginIndexKey(code), refField(ref)]);
  if (typeof user !== "string") return null;
  const rec = await readLogin(user, rosterCommand);
  if (!rec || rec.user !== user || rec.owner !== email || rec.code !== code || refField(rec) !== refField(ref)) return null;
  return loadShelf(rec, "clinician");
}

export async function familyShelf({ code, ticket }: Record<string, unknown>) {
  if (typeof code !== "string" || typeof ticket !== "string" || !/^[a-z0-9_-]{1,40}$/i.test(code)) return null;
  if (!/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]{43}$/.test(ticket)) return null;
  const t = readTicket(ticket, code);
  // A normal enrolment ticket proves membership of a caseload only. Its
  // device id is chosen by the caller, so never use it to select a shelf.
  if (!t || t.self || typeof t.login !== "string" || !/^[a-z0-9]{1,24}\.[A-Za-z0-9_-]{43}$/.test(t.login)) return null;
  const user = t.login.split(".")[0];
  const rec = await readLogin(user, rosterCommand);
  if (!rec || rec.user !== user || rec.code !== code.toLowerCase() || !safeEqualStr(t.login, studioLoginProof(rec))) return null;
  const account = await readAccount(rec.owner, rosterCommand);
  if (account.code.toLowerCase() !== rec.code) return null;
  return loadShelf(rec, "family");
}

// The preview lives only on the clinician's device. Sign exactly what was
// previewed and bind it to one login, so clients cannot publish arbitrary
// content or replay a preview on a different child's account.
function signature(rec: LoginRecord, payload: string) {
  return crypto.createHmac("sha256", process.env.SLP_AUTH_SECRET!)
    .update(JSON.stringify(["studio-draft-v1", rec.owner, studioLoginProof(rec), payload]))
    .digest("base64url");
}

export function signDraft(rec: LoginRecord, activity: StudioActivity): string {
  const payload = Buffer.from(JSON.stringify({ activity, exp: Date.now() + DRAFT_LIFE })).toString("base64url");
  return payload + "." + signature(rec, payload);
}

export function openDraft(rec: LoginRecord, draft: unknown): StudioActivity | null {
  if (typeof draft !== "string") return null;
  const [payload, sig, extra] = draft.split(".");
  if (!payload || !sig || extra !== undefined || !safeEqualStr(sig, signature(rec, payload))) return null;
  try {
    const { activity, exp } = JSON.parse(Buffer.from(payload, "base64url").toString("utf8"));
    return Number.isFinite(exp) && exp > Date.now() ? readActivity(activity) : null;
  } catch { return null; }
}

// A simultaneous publish, login deletion, password reset, invite claim or
// clinician removal must win over a stale writer. Never upsert on conflict.
const STORE_SHELF = `-- studio:shelf
if redis.call("GET", KEYS[1]) ~= ARGV[1] then return 0 end
if (redis.call("GET", KEYS[2]) or "") ~= ARGV[2] then return 0 end
if redis.call("GET", KEYS[3]) ~= ARGV[5] then return 0 end
if redis.call("HGET", KEYS[4], ARGV[6]) ~= ARGV[7] then return 0 end
if ARGV[8] == "" then
  if redis.call("EXISTS", KEYS[5]) == 0 then return 0 end
elseif redis.call("HEXISTS", KEYS[5], ARGV[8]) == 1 then return 0 end
redis.call("SET", KEYS[2], ARGV[3], "EX", ARGV[4])
return 1`;

export async function saveShelf({ rec, raw, ttl }: SharedShelf, activities: StudioActivity[]) {
  const next = JSON.stringify({ createdAt: rec.createdAt, activities });
  const liveRef = rec.inv ? invDataKey(rec.code, rec.inv) : goneKey(rec.code);
  const result = await rosterCommand(["EVAL", STORE_SHELF, 5, loginKey(rec.user), studioShelfKey(rec.code, rec.user),
    "slpcode:" + rec.code, loginIndexKey(rec.code), liveRef,
    JSON.stringify(rec), raw, next, ttl, rec.owner, refField(rec), rec.user, rec.cid]);
  return result === 1;
}
