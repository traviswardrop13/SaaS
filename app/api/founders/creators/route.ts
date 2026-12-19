import { NextRequest, NextResponse } from "next/server";
import { APPLICANTS, approvalKey } from "@/lib/creatorAccess";
import { founderGate } from "@/lib/founder";
import { sendMail } from "@/lib/mail";
import { foreignOrigin } from "@/lib/origin";
import { linkOrigin } from "@/lib/site";
import { authSecretOk, hashToken, kvCmd, randomToken } from "@/lib/slpAuth";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const fail = (status = 503, error = "Couldn’t load the creator list. Please refresh.") =>
  NextResponse.json({ ok: false, error }, { status });

async function list() {
  const raw = await kvCmd(["HGETALL", APPLICANTS]);
  if (!Array.isArray(raw)) return fail();
  const applicants = [];
  for (let i = 0; i + 1 < raw.length; i += 2) {
    const mailStatus = String(raw[i + 1]);
    applicants.push({ email: String(raw[i]), approved: mailStatus !== "waiting", mailStatus });
  }
  applicants.sort((a, b) => Number(a.approved) - Number(b.approved) || a.email.localeCompare(b.email));
  return NextResponse.json({ ok: true, applicants }, { headers: { "Cache-Control": "no-store" } });
}

export async function GET(req: NextRequest) {
  const denied = founderGate(req);
  if (denied) return denied;
  return list();
}

// Claim the one email and set access together. A repeated click cannot
// send a second link, even across workers. Only a refused send is retried.
const APPROVE = `-- creator:approve
local status = redis.call('HGET', KEYS[1], ARGV[1])
if not status then return -1 end
if status ~= 'waiting' and status ~= 'failed' then return 0 end
redis.call('SET', KEYS[2], '1')
redis.call('HSET', KEYS[1], ARGV[1], 'pending')
redis.call('SET', KEYS[3], ARGV[1], 'EX', 900)
return 1`;

const FINISH = `-- creator:delivery
if redis.call('HGET', KEYS[1], ARGV[1]) ~= 'pending' then return 0 end
if ARGV[2] == 'failed' then redis.call('DEL', KEYS[2]) end
return redis.call('HSET', KEYS[1], ARGV[1], ARGV[2])`;

export async function POST(req: NextRequest) {
  const denied = founderGate(req);
  if (denied) return denied;
  if (foreignOrigin(req)) return fail(403, "Please use the founder page.");
  let body: { email?: unknown; action?: unknown };
  try { body = await req.json(); } catch { return fail(400, "Check your request."); }
  const email = typeof body?.email === "string" ? body.email.trim().toLowerCase() : "";
  if (email.length > 120 || !/^[^@\s<>,;"]+@[^@\s<>,;"]+\.[^@\s<>,;"]+$/.test(email)) return fail(400, "Enter one email address.");

  // Google Form applications are added here by the founder. Keeping an
  // address on the list alone neither sends mail nor creates a login.
  if (body.action === "add") {
    if (await kvCmd(["HSETNX", APPLICANTS, email, "waiting"]) === undefined) return fail();
    return list();
  }
  if (body.action !== "approve") return fail(400, "Choose Add or Approve.");
  if (!authSecretOk()) return fail(503, "Set up Sona sign-in before approving creators.");

  const token = "creator_" + randomToken();
  const key = "slptok:" + hashToken(token);
  const won = await kvCmd(["EVAL", APPROVE, 3, APPLICANTS, approvalKey(email), key, email]);
  if (won === -1) return fail(404, "Add the applicant first.");
  if (won === 0) return list();
  if (won !== 1) return fail();

  const base = linkOrigin(new URL(req.url).origin);
  const link = base + "/api/slp/auth/verify?token=" + token;
  const retry = base + "/slp-login.html";
  const sent = await sendMail({
    to: email,
    subject: "You're in! Open your Creator Hub",
    text: "Welcome to the Sona Creator Program! Pick a hook and follow the steps to make your first video.\n\nSign in to your Creator Hub: " + link +
      "\n\nThis link works once for 15 minutes. Need a fresh link? Use the same email at " + retry,
    html: '<p>Welcome to the Sona Creator Program! Pick a hook and follow the steps to make your first video.</p>' +
      '<p><a href="' + link + '">Sign in to your Creator Hub</a></p>' +
      '<p>This link works once for 15 minutes. Need a fresh link? <a href="' + retry + '">Sign in with the same email</a>.</p>',
    idempotencyKey: "creator-approval-" + hashToken(email),
  }, { channel: "resend", retry429Ms: 1100 });

  // A lost reply may mean the message is already in their inbox. Keep
  // the link live and the delivery pending, never send a duplicate.
  if (sent.ok || sent.status > 0 || sent.via === "none") {
    const status = sent.ok ? "sent" : "failed";
    if (await kvCmd(["EVAL", FINISH, 2, APPLICANTS, key, email, status]) === undefined) return fail();
  }
  return list();
}
