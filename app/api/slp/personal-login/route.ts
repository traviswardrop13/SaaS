import { NextRequest, NextResponse } from "next/server";
import { liveSession, readSession, kvConfigured } from "@/lib/slpAuth";
import { ensurePersonalLogin } from "@/lib/slpPersonalLogin";
import { rateLimit } from "@/lib/rateLimit";

export const runtime = "nodejs";

function error(status: number, message: string) {
  return NextResponse.json({ ok: false, error: message }, { status, headers: { "Cache-Control": "no-store" } });
}

export async function POST(req: NextRequest) {
  if (req.headers.get("origin") !== new URL(req.url).origin) return error(403, "Open this from your dashboard.");
  if (req.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "application/json") {
    return error(415, "Use the dashboard form.");
  }
  let session;
  try { session = await liveSession(readSession(req)); }
  catch { return error(401, "Sign in to your dashboard first."); }
  if (!session) return error(401, "Sign in to your dashboard first.");
  const body = await req.json().catch(() => null);
  if (!body || !["ensure", "reset"].includes(body.action)) return error(400, "Choose an action.");
  // The signed-in session alone selects the account. The email protects a
  // stale dashboard tab when another person signs in on the same browser.
  if (body.email !== session.email) return error(409, "Your sign-in changed. Refresh your dashboard.");
  const reset = body.action === "reset";
  if (reset && (typeof body.user !== "string" || !body.user)) return error(400, "Choose your app login.");
  if (!kvConfigured()) return error(503, "App login is unavailable. Please try again.");
  const limit = await rateLimit(req, {
    key: reset ? "slppersonalreset" : "slppersonal", limit: reset ? 12 : 180, windowSec: 3600, v6prefix: true,
  });
  if (limit) {
    limit.headers.set("Cache-Control", "no-store");
    return limit;
  }
  try {
    const result = await ensurePersonalLogin(session, reset ? body.user : undefined);
    if (!result.ok) {
      return error(result.status, result.status === 401
        ? "Sign in to your dashboard again to get your app login."
        : "Your account changed. Refresh your dashboard.");
    }
    return NextResponse.json(result, { headers: { "Cache-Control": "no-store" } });
  } catch {
    return error(503, "Couldn't load your app login. Try again.");
  }
}
