import { approvalKey, creatorSession, membersKey, removedKey } from "@/lib/creatorAccess";
import { creatorPay } from "@/lib/creatorConfig";
import { creatorContent } from "@/lib/creatorContent";
import { latestCreatorTrends } from "@/lib/creatorTrends";
import { firstVideoUsed } from "@/lib/creatorVideos";
import { kvCmd } from "@/lib/slpAuth";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

// A second click, tab or device always gets the original deadline. Check the
// session marker again here so a racing deletion or removal cannot be undone.
const JOIN = `-- creator:join
local since = tonumber(redis.call('GET', KEYS[5]))
if redis.call('EXISTS', KEYS[4]) == 0 or not since or since > tonumber(ARGV[4])
   or redis.call('EXISTS', KEYS[3]) == 1 then return -1 end
local at = redis.call('GET', KEYS[2])
if at then return at end
redis.call('HSET', KEYS[1], ARGV[1], ARGV[3])
redis.call('SET', KEYS[2], ARGV[2])
return ARGV[2]`;

function reply(body: object, status = 200) {
  return Response.json(body, { status, headers: { "Cache-Control": "private, no-store" } });
}

async function hub(req: Request, apply: boolean) {
  const unavailable = () => reply({ ok: false, error: "Please try again in a moment." }, 503);
  const denied = () => reply({ ok: false, error: "Creator access is closed. Message the Sona team for help." }, 403);
  try {
    const session = await creatorSession(req);
    if (!session) return reply({ ok: false, error: "Please sign in again." }, 401);
    const { email, removed, issuedAt } = session;
    let approvedAt = session.approvedAt;
    if (apply) {
      if (removed) return denied();
      if (!req.headers.get("origin") || !/^application\/json(?:;|$)/i.test(req.headers.get("content-type") || "") ||
          Number(req.headers.get("content-length")) > 2048) return reply({ ok: false }, 400);
      const raw = await req.text();
      let form;
      try { form = raw.length <= 2048 && JSON.parse(raw); } catch { form = null; }
      const { role, platform, followers, agree } = form || {};
      const handle = typeof form?.handle === "string" ? form.handle.trim().replace(/^@/, "") : "";
      if (agree !== true || !["SLP","SLPA","Student","Other"].includes(role) ||
          !["TikTok","Instagram","YouTube Shorts","Facebook"].includes(platform) ||
          !["0–999","1K–9,999","10K–99,999","100K+"].includes(followers) ||
          !/^[\p{L}\p{M}\p{N}._-]{1,80}$/u.test(handle)) {
        return reply({ ok: false, error: "Choose your role, platform and followers, enter your handle and agree to the rules." }, 400);
      }
      const now = new Date().toISOString();
      const profile = { role, platform, followers, handle: "@" + handle, agreedAt: now, approvedAt: now, removed: false };
      const result = await kvCmd(["EVAL", JOIN, 5, membersKey, approvalKey(email), removedKey(email),
        "slpacct:" + email, "slpsessfrom:" + email, email, now, JSON.stringify(profile), issuedAt]);
      if (result === -1) return denied();
      if (typeof result !== "string" || !Number.isFinite(Date.parse(result))) return unavailable();
      approvedAt = result;
    }
    const content = approvedAt ? { ...creatorContent, trends: await latestCreatorTrends() } :
      { firstVideoUsed: removed || await firstVideoUsed(email) };
    return reply({ ok: true, approved: !!approvedAt, approvedAt, removed, now: new Date().toISOString(), pay: creatorPay, ...content });
  } catch { return unavailable(); }
}

export function GET(req: Request) { return hub(req, false); }
export function POST(req: Request) { return hub(req, true); }
