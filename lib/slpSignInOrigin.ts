import { NextRequest, NextResponse } from "next/server";
import { APP_ORIGIN } from "@/lib/site";
import { foreignOrigin } from "@/lib/origin";

// The opt-in can ask for a link or redeem a code from www or the apex.
// Both POSTs go directly to app so each host-only cookie lands on the host
// that serves the dashboard. Never grant this exception to private routes.
function homepageOrigin(req: NextRequest): string | null {
  const origin = req.headers.get("origin");
  return new URL(req.url).origin === APP_ORIGIN &&
    (origin === "https://www.speaksona.com" || origin === "https://speaksona.com") ? origin : null;
}

function allowHomepage(response: NextResponse, origin: string) {
  response.headers.set("Access-Control-Allow-Origin", origin);
  response.headers.set("Access-Control-Allow-Credentials", "true");
  response.headers.append("Vary", "Origin");
  return response;
}

export function signInOptions(req: NextRequest) {
  const origin = homepageOrigin(req);
  if (!origin) return new NextResponse(null, { status: 403 });
  return allowHomepage(new NextResponse(null, { status: 204, headers: {
    "Access-Control-Allow-Methods": "POST",
    "Access-Control-Allow-Headers": "Content-Type",
  } }), origin);
}

export async function signInPost(req: NextRequest, handle: (req: NextRequest) => Promise<NextResponse>) {
  const homepage = homepageOrigin(req);
  if (!homepage && foreignOrigin(req)) {
    return NextResponse.json({ ok: false, error: "Sign in from the Sona sign-in page." }, { status: 403 });
  }
  const response = await handle(req);
  response.headers.set("Cache-Control", "no-store");
  return homepage ? allowHomepage(response, homepage) : response;
}
