import { NextRequest } from "next/server";
import { approvalKey, membersKey, removedKey } from "@/lib/creatorAccess";
import { founderGate } from "@/lib/founder";
import { foreignOrigin } from "@/lib/origin";
import { kvCmd } from "@/lib/slpAuth";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

function reply(body: object, status = 200) {
  return Response.json(body, { status, headers: { "Cache-Control": "private, no-store" } });
}
const unavailable = () => reply({ ok: false, error: "Couldn’t load the creator list. Please refresh." }, 503);

export async function GET(req: NextRequest) {
  const denied = founderGate(req);
  if (denied) return denied;
  const rows = await kvCmd(["HGETALL", membersKey]);
  if (!Array.isArray(rows)) return unavailable();
  const creators = [];
  try {
    for (let i = 0; i < rows.length; i += 2) {
      const { approvedAt, role, platform, handle, followers, removed } = JSON.parse(rows[i + 1]);
      creators.push({ email: rows[i], approvedAt, role, platform, handle, followers, removed });
    }
  } catch { return unavailable(); }
  return reply({ ok: true, creators });
}

// A founder checks the Google Form response. Never grant access based on
// an email alone. A new grant requires a verified Sona account, and the
// member and deadline are written together so a retry cannot restart either.
const APPROVE = `-- creator:approve
if redis.call('EXISTS', KEYS[3]) == 1 then return -2 end
local account = redis.call('GET', KEYS[4])
local since = tonumber(redis.call('GET', KEYS[5]))
if not account or not since or since <= 0 or since > tonumber(ARGV[4]) then return -1 end
if cjson.decode(account).email ~= ARGV[1] then return -1 end
local raw = redis.call('HGET', KEYS[1], ARGV[1])
local at = redis.call('GET', KEYS[2])
if raw then
  local member = cjson.decode(raw)
  if member.removed then return -2 end
  if not at or member.approvedAt ~= at then return -3 end
  return at
end
if at then return -3 end
redis.call('HSET', KEYS[1], ARGV[1], ARGV[3])
redis.call('SET', KEYS[2], ARGV[2])
return ARGV[2]`;

// Revoke access in the same operation that updates the founder list. Leave
// submissions and payments available for the founder to settle.
const REMOVE = `-- creator:remove
local raw = redis.call('HGET', KEYS[1], ARGV[1])
if not raw then return 0 end
local member = cjson.decode(raw)
member.removed = true
redis.call('HSET', KEYS[1], ARGV[1], cjson.encode(member))
redis.call('SET', KEYS[3], '1')
redis.call('DEL', KEYS[2])
return 1`;

export async function POST(req: NextRequest) {
  const denied = founderGate(req);
  if (denied) return denied;
  if (foreignOrigin(req)) return reply({ ok: false, error: "Please use the founder page." }, 403);
  const data = await req.json().catch(() => null);
  const email = typeof data?.email === "string" ? data.email.trim().toLowerCase() : "";
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email) || (data.action === "approve" && email.length > 120)) {
    return reply({ ok: false, error: "Enter the applicant’s Sona email." }, 400);
  }
  if (data.action === "approve") {
    if (data.reviewed !== true) {
      return reply({ ok: false, error: "Review the application and confirm the applicant agreed to the rules." }, 400);
    }
    const handle = typeof data.handle === "string" ? data.handle.trim() : "";
    if ((data.handle !== undefined && typeof data.handle !== "string") ||
        (handle && !/^@?[\p{L}\p{M}\p{N}._-]{1,80}$/u.test(handle))) {
      return reply({ ok: false, error: "Enter a social handle or leave it blank." }, 400);
    }
    const now = new Date(), approvedAt = now.toISOString();
    const member = {
      source: "google-form", handle: handle ? "@" + handle.replace(/^@/, "") : "",
      agreementConfirmedAt: approvedAt, approvedAt, removed: false,
    };
    const result = await kvCmd(["EVAL", APPROVE, 5, membersKey, approvalKey(email), removedKey(email),
      "slpacct:" + email, "slpsessfrom:" + email, email, approvedAt, JSON.stringify(member), now.getTime()]);
    if (result === -1) return reply({ ok: false, error: "No verified account found. Ask the applicant to sign in to Sona with this email first." }, 409);
    if (result === -2) return reply({ ok: false, error: "This creator was removed and cannot be approved again here." }, 403);
    if (typeof result !== "string" || !Number.isFinite(Date.parse(result))) return unavailable();
    return reply({ ok: true, approvedAt: result });
  }
  if (data.action !== "remove") return reply({ ok: false }, 400);
  const result = await kvCmd(["EVAL", REMOVE, 3, membersKey, approvalKey(email), removedKey(email), email]);
  if (result === 0) return reply({ ok: false, error: "Creator not found." }, 404);
  return result === 1 ? reply({ ok: true }) : unavailable();
}
