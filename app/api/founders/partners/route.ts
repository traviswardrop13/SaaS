import { NextRequest } from "next/server";
import { founderGate } from "@/lib/founder";
import { foreignOrigin } from "@/lib/origin";
import { decide, reviewRows } from "@/lib/partnerSales";
import { partnersOn, noCache, unavailable } from "@/lib/partners";

export const dynamic = "force-dynamic";

export async function GET(req: NextRequest) {
  const denied = founderGate(req);
  if (denied) return denied;
  const offset = Number(new URL(req.url).searchParams.get("offset") || "0");
  if (!Number.isSafeInteger(offset) || offset < 0) return noCache({ ok: false }, 400);
  try {
    if (!partnersOn()) return noCache({ ok: true, enabled: false });
    return noCache({ ok: true, enabled: true, ...await reviewRows(offset) });
  } catch { return unavailable(); }
}

export async function POST(req: NextRequest) {
  const denied = founderGate(req);
  if (denied) return denied;
  if (!partnersOn() || foreignOrigin(req) || req.headers.get("origin") !== new URL(req.url).origin) return noCache({ ok: false }, 403);
  const data = await req.json().catch(() => null);
  if (!data || typeof data.ref !== "string" || typeof data.action !== "string" ||
      !Number.isSafeInteger(data.cents) || data.cents <= 0) return noCache({ ok: false }, 400);
  try {
    if (await decide(data.ref, data.action, data.checked === true, data.cents, data.priorRecovered)) return noCache({ ok: true });
    return noCache({ ok: false, error: "This payment isn’t eligible for that change. Refresh and check it again." }, 409);
  } catch { return unavailable(); }
}
