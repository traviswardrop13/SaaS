import { NextRequest, NextResponse } from "next/server";
import { excludeCare } from "@/lib/partnerGuard";
import { locked, lockedPage, PREVIEW_COOKIE, previewToken } from "@/lib/launch";
import { slpAppRequest, slpAppPageAllowed } from "@/lib/slpApp";

/**
 * The launch lock (Travis, 30 Sep 2026; see LAUNCH_AT in lib/launch.ts).
 * Until launch day, a family page answers with the lock page instead, at the
 * same address: after launch a reload of that address is the real page, and
 * the iPhone app, which loads the site on every open, needs no new build.
 * Everything else passes: the websites, the clinician's dashboard, the API,
 * and every picture, script and sound. Selected family routes set an
 * exclusion cookie independently of this lock.
 * With LAUNCH_LOCK off (Travis reopened the app early, 30 Sep 2026) nothing
 * is locked at all.
 */
export async function middleware(req: NextRequest) {
  // The clinicians' own app (lib/slpApp, 16 Nov 2026) is the dashboard alone:
  // any other page goes there, before it is sent (the pages check too).
  const pathname = req.nextUrl.pathname;
  // Exclude family invites, logins and caseload syncs even before any
  // consent to share practice. Never send a care request to a sales page.
  if (pathname.startsWith("/api/")) return excludeCare(req, NextResponse.next());
  const annualOfferPage = pathname === "/cybermonday" || pathname.startsWith("/cybermonday/");
  if (slpAppRequest(req.headers.get("user-agent")) && (annualOfferPage || !slpAppPageAllowed(pathname))) {
    const url = req.nextUrl.clone();
    url.pathname = "/slp.html";
    url.search = "";
    return NextResponse.redirect(url);
  }
  if (!locked() || !lockedPage(pathname)) {
    if (pathname === "/join.html" || req.nextUrl.searchParams.has("slp")) return excludeCare(req, NextResponse.next());
    return NextResponse.next();
  }
  // The team door: a cookie only the founder key can make (app/api/launch/preview).
  const key = process.env.FOUNDER_KEY || "";
  const given = req.cookies.get(PREVIEW_COOKIE)?.value || "";
  if (key.length >= 12 && given && given === (await previewToken(key))) return NextResponse.next();
  const url = req.nextUrl.clone();
  url.pathname = "/launching.html";
  url.search = "";
  return NextResponse.rewrite(url);
}

export const config = { matcher: ["/((?!api/|_next/).*\\.html)", "/cybermonday/:path*", "/api/slp/redeem", "/api/slp/covered", "/api/family/login", "/api/pilot"] };
