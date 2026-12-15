import { randomBytes } from "node:crypto";
import { NextRequest } from "next/server";
import { foreignOrigin } from "@/lib/origin";
import { rateLimit } from "@/lib/rateLimit";
import { cookieOptions, VISITOR_COOKIE, visitorPattern } from "@/lib/partnerGuard";
import { creator, noCache, partnerOffer, publicCode, read, ticketKey, unavailable, visitorAllowed } from "@/lib/partners";

export const dynamic = "force-dynamic";
const closed = () => noCache({ ok: false }, 404);

export async function GET(req: NextRequest) {
  const offer = partnerOffer();
  const q = new URL(req.url).searchParams;
  const via = q.get("via") || "";
  if (!offer || foreignOrigin(req) || !publicCode.test(via) || [...q].length !== 1) return closed();
  const limited = await rateLimit(req, { key: "partnerpage", limit: 120, windowSec: 3600 });
  if (limited) return limited;
  try {
    if (!(await visitorAllowed(req)) || !(await creator(via))) return closed();
    const res = noCache({ ok: true, offer: offer.recurring ? "Sona Premium" : "Lifetime access",
      price: "$" + (offer.priceCents / 100).toFixed(2).replace(/\.00$/, ""), recurring: offer.recurring });
    if (!req.cookies.has(VISITOR_COOKIE)) res.cookies.set(VISITOR_COOKIE, randomBytes(16).toString("hex"), cookieOptions);
    return res;
  } catch { return unavailable(); }
}

export async function POST(req: NextRequest) {
  const offer = partnerOffer();
  const visitor = req.cookies.get(VISITOR_COOKIE)?.value || "";
  if (!offer || !visitorPattern.test(visitor) || foreignOrigin(req) || new URL(req.url).search ||
      req.headers.get("origin") !== new URL(req.url).origin || Number(req.headers.get("content-length")) > 512) return closed();
  const limited = await rateLimit(req, { key: "partnercheckout", limit: 20, windowSec: 3600 });
  if (limited) return limited;
  const b = await req.json().catch(() => null);
  if (!b || typeof b.via !== "string" || !publicCode.test(b.via) || b.noClient !== true ||
      b.publicPost !== true || Object.keys(b).length !== 3) return closed();
  try {
    if (!(await visitorAllowed(req)) || !(await creator(b.via))) return closed();
    const ref = "sp_" + randomBytes(16).toString("hex");
    const ticket = { code: b.via, visitor, bps: offer.bps, live: offer.live, plan: offer.recurring || "once", created: Date.now() };
    // Short attribution window. Keep proof longer for delayed Stripe events.
    if (await read("SET", ticketKey(ref), JSON.stringify(ticket), "NX", "EX", 60 * 86400) !== "OK") return unavailable();
    return noCache({ ok: true, url: offer.url + "?client_reference_id=" + ref });
  } catch { return unavailable(); }
}
