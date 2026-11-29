import { NextRequest, NextResponse } from "next/server";
import { parentWebhook } from "@/lib/parentOffer";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export async function POST(req: NextRequest) {
  const sig = req.headers.get("stripe-signature");
  if (!sig) return NextResponse.json({ ok: false }, { status: 400 });
  try {
    const body = await req.text();
    if (body.length > 256 * 1024) return NextResponse.json({ ok: false }, { status: 413 });
    const result = await parentWebhook(body, sig);
    return NextResponse.json({ ok: result === "ok" }, { status: result === "ok" ? 200 : 400 });
  } catch {
    // Ask Stripe to retry; don't disclose email, signature, or identifiers.
    return NextResponse.json({ ok: false }, { status: 503 });
  }
}
