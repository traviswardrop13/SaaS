import { NextRequest, NextResponse } from "next/server";
import { kvCmd, readSession, liveSession, quickExpiry } from "@/lib/slpAuth";
import { GAMES } from "@/lib/sonaCatalog";

export const runtime = "nodejs";

// GET → who is the signed-in SLP (from the session cookie), with their account.
export async function GET(req: NextRequest) {
  const s = await liveSession(readSession(req));
  const headers = { "Cache-Control": "no-store" };
  if (!s) {
    if (!quickExpiry(req)) return NextResponse.json({ ok: false }, { headers });
    const games = GAMES.map(({ key, name, ages, pic }) => ({ key, name, ages, pic }));
    return NextResponse.json({ ok: false, quick: true, games }, { headers });
  }
  let acct: Record<string, unknown> | null = null;
  try {
    const raw = await kvCmd(["GET", "slpacct:" + s.email]);
    if (raw) acct = JSON.parse(String(raw));
  } catch {
    acct = null;
  }
  const code = (acct && (acct.code as string)) || "";
  // A read never makes a password. Only the verified dashboard can request
  // initial issuance or an explicit reset through the separate POST.
  const user = acct ? await kvCmd(["GET", "slppersonal:" + s.email]) : undefined;
  return NextResponse.json({
    ok: true,
    email: s.email,
    appLogin: typeof user === "string" ? user : user === null ? null : undefined,
    code,
    familyKey: (acct && (acct.familyKey as string)) || "",
    name: (acct && (acct.name as string)) || "",
    clinic: (acct && (acct.clinic as string)) || "",
    onboarded: !!code,
    creatorCardHidden: acct?.creatorCardHidden === true,
  }, { headers });
}
