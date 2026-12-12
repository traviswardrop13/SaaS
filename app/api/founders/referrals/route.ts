import { NextRequest, NextResponse } from "next/server";
import { founderGate } from "@/lib/founder";
import { kvCmd } from "@/lib/slpAuth";
import { referralStats, REFERRERS } from "@/lib/referral";

/**
 * FOUNDER VIEW OF REFER 3 SLPs: every clinician whose link brought in another
 * clinician, how many signed up, how many are on a free trial, how many pay,
 * and whether their own Sona Pro should be free (3 or more paying). The
 * coupon is applied by the webhook and the daily cron, not by this page.
 * The old $8-a-month hand payout is no longer totaled here. Behind
 * FOUNDER_KEY, from a header.
 */
export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export async function GET(req: NextRequest) {
  const stop = founderGate(req);
  if (stop) return stop;
  const raw = await kvCmd(["SMEMBERS", REFERRERS]);
  const who = Array.isArray(raw) ? (raw as unknown[]).filter((m): m is string => typeof m === "string").slice(0, 500) : [];
  const rows = [];
  for (const email of who) {
    const st = await referralStats(email);
    rows.push({ email, ...st });
  }
  rows.sort((a, b) => Number(b.free) - Number(a.free) || b.paying - a.paying || b.signedUp - a.signedUp);
  return NextResponse.json({ ok: true, rows, free: rows.filter((r) => r.free).length }, { headers: { "Cache-Control": "no-store" } });
}
