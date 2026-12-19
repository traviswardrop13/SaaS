import { NextRequest, NextResponse } from "next/server";
import { approvalKey } from "@/lib/creatorAccess";
import { slpAppRequest } from "@/lib/slpApp";
import { kvCmd, readSession, liveSession } from "@/lib/slpAuth";

export const runtime = "nodejs";

// GET → who is the signed-in SLP (from the session cookie), with their account.
export async function GET(req: NextRequest) {
  const s = await liveSession(readSession(req));
  if (!s) return NextResponse.json({ ok: false });
  let acct: Record<string, unknown> | null = null;
  try {
    const raw = await kvCmd(["GET", "slpacct:" + s.email]);
    if (raw) acct = JSON.parse(String(raw));
  } catch {
    acct = null;
  }
  // This flag only chooses the menu link. The content and earnings routes
  // independently require a live, verified session and a current grant.
  const creator = !slpAppRequest(req.headers.get("user-agent")) && !!acct &&
    await kvCmd(["GET", approvalKey(s.email)]) === "1";
  const code = (acct && (acct.code as string)) || "";
  return NextResponse.json({
    ok: true,
    email: s.email,
    code,
    familyKey: (acct && (acct.familyKey as string)) || "",
    name: (acct && (acct.name as string)) || "",
    clinic: (acct && (acct.clinic as string)) || "",
    onboarded: !!code,
    creator,
  }, { headers: { "Cache-Control": "private, no-store" } });
}
