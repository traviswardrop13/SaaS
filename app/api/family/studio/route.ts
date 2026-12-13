import { NextRequest, NextResponse } from "next/server";
import { familyShelf, studioBody, studioError, studioJson, unavailable } from "@/lib/studioSharing";

export const runtime = "nodejs";

// Read-only. A family never needs to buy its own creator plan to play
// something their clinician published for their login.
export async function POST(req: NextRequest) {
  try {
    const body = await studioBody(req, "family");
    if (body instanceof NextResponse) return body;
    const shelf = await familyShelf(body);
    if (!shelf) return studioError("Sign in again with your family login.", 401);
    return studioJson({ ok: true, activities: shelf.activities });
  } catch { return unavailable(); }
}
