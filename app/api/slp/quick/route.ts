import { NextRequest, NextResponse } from "next/server";
import { foreignOrigin } from "@/lib/origin";
import { rateLimit } from "@/lib/rateLimit";
import { quickExpiry } from "@/lib/slpAuth";
import { launchSessionGame } from "@/lib/slpPlay";

export const runtime = "nodejs";

// Quick access only opens a temporary practice game on this screen. There
// is no account here, even when the submitted address belongs to one.
export async function POST(req: NextRequest) {
  const result = await play(req);
  result.headers.set("Cache-Control", "no-store");
  return result;
}

async function play(req: NextRequest) {
  if (foreignOrigin(req)) {
    return NextResponse.json({ ok: false, error: "Open the game from your dashboard." }, { status: 403 });
  }
  const exp = quickExpiry(req);
  if (!exp) return NextResponse.json({ ok: false, error: "Enter your email again to play." }, { status: 401 });
  const limited = await rateLimit(req, { key: "slp-quick", limit: 120, windowSec: 3600 });
  if (limited) return limited;
  return launchSessionGame(req, exp, "games");
}
