import { NextResponse } from "next/server";
import { clearCookie, clearQuickCookie } from "@/lib/slpAuth";

export const runtime = "nodejs";

export async function POST() {
  const res = NextResponse.json({ ok: true });
  res.headers.set("Set-Cookie", clearCookie());
  res.headers.append("Set-Cookie", clearQuickCookie());
  return res;
}
