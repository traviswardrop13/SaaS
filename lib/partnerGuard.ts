import { NextRequest, NextResponse } from "next/server";

// Edge-safe. A single bit excludes this browser across ALL clinics, including
// a team member's families. Never copy a clinic code, ticket, or child id.
export const CARE_COOKIE = "sona_care";
export const VISITOR_COOKIE = "sona_public";
export const visitorPattern = /^[a-f0-9]{32}$/;
export const denyKey = (visitor: string) => "partner:care:" + visitor;
export const cookieOptions = {
  httpOnly: true, secure: true, sameSite: "lax" as const, path: "/", maxAge: 400 * 86400,
};

// Even a visit to a family invitation disqualifies this browser. If a public
// checkout was started first, block the pending commission too. This must
// never hold up access to a family's practice, even during a store outage.
export async function excludeCare(req: NextRequest, response: NextResponse) {
  const visitor = req.cookies.get(VISITOR_COOKIE)?.value || "";
  if (process.env.SONA_PARTNERS !== "1" && !visitor) return response;
  response.cookies.set(CARE_COOKIE, "1", cookieOptions);
  if (!visitorPattern.test(visitor)) return response;
  const url = process.env.KV_REST_API_URL || process.env.UPSTASH_REDIS_REST_URL;
  const secret = process.env.KV_REST_API_TOKEN || process.env.UPSTASH_REDIS_REST_TOKEN;
  if (url && secret) {
    try {
      await fetch(url, {
        method: "POST", signal: AbortSignal.timeout(1800),
        headers: { Authorization: "Bearer " + secret, "Content-Type": "application/json" },
        body: JSON.stringify(["SET", denyKey(visitor), "1"]),
      });
    } catch { /* Leave the visitor cookie in place so the next check retries. */ }
  }
  return response;
}
