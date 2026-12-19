import { NextRequest } from "next/server";
import { retiredCheckout } from "@/lib/therapistAccess";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export function POST(req: NextRequest) {
  return retiredCheckout(req);
}
