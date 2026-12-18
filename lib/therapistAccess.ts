import { NextRequest, NextResponse } from "next/server";
import { liveSession, readSession } from "@/lib/slpAuth";

// Old tabs, bookmarks and campaign links can still reach these handlers.
// Keep public callers separate from the signed-in plan and portal endpoints.
export function freeTherapistAccess() {
  return NextResponse.json(
    { ok: false, retired: true, error: "Free for you and every family you work with." },
    { status: 410, headers: { "Cache-Control": "no-store" } },
  );
}

export async function retiredCheckout(req: NextRequest) {
  if (!await liveSession(readSession(req))) {
    return NextResponse.json({ ok: false, error: "sign in required" }, { status: 401 });
  }
  return freeTherapistAccess();
}
