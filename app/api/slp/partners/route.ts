import { NextRequest } from "next/server";
import { readSession, liveSession } from "@/lib/slpAuth";
import { rateLimit } from "@/lib/rateLimit";
import { foreignOrigin } from "@/lib/origin";
import { linkOrigin } from "@/lib/site";
import { myCode, noCache, partnerOffer, unavailable, webOnly } from "@/lib/partners";
import { partnerTotals } from "@/lib/partnerSales";

export const dynamic = "force-dynamic";
export function GET(req: NextRequest) { return handle(req, false); }
export function POST(req: NextRequest) { return handle(req, true); }

async function handle(req: NextRequest, enroll: boolean) {
  if (!webOnly(req) || foreignOrigin(req)) return noCache({ ok: false }, 403);
  const session = await liveSession(readSession(req));
  if (!session?.email) return noCache({ ok: false }, 401);
  const offer = partnerOffer();
  if (!offer) return noCache({ ok: !enroll, enabled: false }, enroll ? 403 : 200);
  const limited = await rateLimit(req, { key: "partnerdash", limit: 90, windowSec: 3600 });
  if (limited) return limited;
  if (enroll) {
    const consent = await req.json().catch(() => null);
    if (req.headers.get("origin") !== new URL(req.url).origin || consent?.accept !== true) return noCache({ ok: false }, 400);
  }
  try {
    const code = await myCode(session.email, enroll);
    if (code === null) return noCache({ ok: false, enabled: false }, 403);
    const link = code ? linkOrigin(new URL(req.url).origin) + "/discover.html?via=" + code : "";
    return noCache({ ok: true, enabled: true, joined: !!code, link, rateLabel: offer.bps / 100 + "%",
      ...await partnerTotals(code) });
  } catch { return unavailable(); }
}
