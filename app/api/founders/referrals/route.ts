import { NextRequest, NextResponse } from "next/server";
import { founderGate } from "@/lib/founder";
import { kvCmd } from "@/lib/slpAuth";
import { referralStats, REFERRERS } from "@/lib/referral";

// Historical therapist referral counts. The former threshold is informational only.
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
