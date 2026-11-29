import { NextRequest, NextResponse } from "next/server";
import { parentOrigin, parentCheckoutStartUrl, PARENT_COOKIE, PARENT_COOKIE_AGE, parentAccount, parentPremiumStatus,
  createParentCheckout, issueParentChallenge, useParentChallenge, forgetParentDevice } from "@/lib/parentOffer";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
const respond = (payload: object, status = 200) => NextResponse.json(payload,
  { status, headers: { "Cache-Control": "no-store" } });
const cookie = (res: NextResponse, value: string, maxAge: number) => {
  res.cookies.set(PARENT_COOKIE, value, { path: "/", maxAge, secure: true, httpOnly: true, sameSite: "lax" });
  return res;
};

export async function GET(req: NextRequest) {
  try {
    const who = await parentAccount(req.cookies.get(PARENT_COOKIE)?.value);
    if (!who) return respond({ signedIn: false, premium: false, saleOpen: Boolean(parentCheckoutStartUrl()) });
    return respond({ signedIn: true, premium: await parentPremiumStatus(who.account), saleOpen: Boolean(parentCheckoutStartUrl()) });
  } catch { return respond({ error: "Couldn’t verify access. Try again." }, 503); }
}
export async function POST(req: NextRequest) {
  try {
    if (req.headers.get("origin") !== parentOrigin() || !/^application\/json(?:;|$)/i.test(req.headers.get("content-type") || ""))
      return respond({ error: "Request refused." }, 403);
    const raw = await req.text();
    if (raw.length > 1024) return respond({ error: "Request too long." }, 413);
    let input;
    try { input = JSON.parse(raw); } catch { return respond({ error: "Invalid request." }, 400); }
    if (!input || typeof input !== "object" || Array.isArray(input)) return respond({ error: "Invalid request." }, 400);
    const tok = req.cookies.get(PARENT_COOKIE)?.value;
    if (input.action === "start") {
      const out = await issueParentChallenge(req, input.email);
      if ("invalid" in out) return respond({ error: "Enter a valid email address." }, 400);
      if ("throttled" in out) return respond({ error: "Too many requests. Try again later." }, 429);
      return respond({ challenge: out.challenge });
    }
    if (input.action === "verify") {
      const updated = await useParentChallenge(req, input.email, input.challenge, input.code);
      if (!updated) return respond({ error: "That code is invalid or expired. Request a new code." }, 400);
      return cookie(respond({ signedIn: true }), updated, PARENT_COOKIE_AGE);
    }
    if (input.action === "logout") {
      await forgetParentDevice(tok);
      return cookie(respond({ signedIn: false, premium: false }), "", 0);
    }
    if (input.action === "checkout") {
      const who = await parentAccount(tok);
      if (!who) return respond({ error: "Verify your email before checking out." }, 401);
      return respond(await createParentCheckout(who));
    }
    return respond({ error: "Invalid request." }, 400);
  } catch { return respond({ error: "Couldn’t complete this request. Try again." }, 503); }
}
