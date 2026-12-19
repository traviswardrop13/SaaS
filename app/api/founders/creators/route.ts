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
  if (data?.action !== "remove" || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return reply({ ok: false }, 400);
  const result = await kvCmd(["EVAL", REMOVE, 3, membersKey, approvalKey(email), removedKey(email), email]);
  if (result === 0) return reply({ ok: false, error: "Creator not found." }, 404);
  return result === 1 ? reply({ ok: true }) : unavailable();
}
