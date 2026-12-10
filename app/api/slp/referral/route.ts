import { NextRequest, NextResponse } from "next/server";
import { readSession, liveSession, kvConfigured } from "@/lib/slpAuth";
import { rateLimit } from "@/lib/rateLimit";
import { linkOrigin } from "@/lib/site";
import { refCodeFor, referralStats } from "@/lib/referral";

/**
 * REFER 3 SLPs (10 Dec 2026): the signed-in clinician's own referral link,
 * and how many therapists it brought in. The first ask makes the code.
 * Open to a locked account too: sharing Sona needs no plan of your own.
 * The free Sona Pro itself is applied by the Stripe webhook and the daily
 * cron, never by opening this page.
 */
export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export async function GET(req: NextRequest) {
  let s;
  try { s = await liveSession(readSession(req)); } catch { s = null; }
  if (!s || !s.email) return NextResponse.json({ ok: false, error: "Please sign in." }, { status: 401 });
  const limited = await rateLimit(req, { key: "slpreferral", limit: 60, windowSec: 3600 });
  if (limited) return limited;
  if (!kvConfigured()) return NextResponse.json({ ok: false, error: "Couldn't load your link just now." }, { status: 503 });
  const code = await refCodeFor(s.email);
  if (!code) return NextResponse.json({ ok: false, error: "Couldn't load your link just now. Try again in a moment." }, { status: 503 });
  const stats = await referralStats(s.email);
  if (!stats.complete) return NextResponse.json({ ok: false, error: "Couldn't load your link just now. Try again in a moment." }, { status: 503 });
  return NextResponse.json(
    {
      ok: true,
      link: linkOrigin(new URL(req.url).origin) + "/?ref=" + code,
      ...stats,
    },
    { headers: { "Cache-Control": "no-store" } },
  );
}
