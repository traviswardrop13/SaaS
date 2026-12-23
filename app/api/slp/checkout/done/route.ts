import { NextRequest, NextResponse } from "next/server";
import Stripe from "stripe";
import { kvConfigured } from "@/lib/slpAuth";
import { rateLimit } from "@/lib/rateLimit";
import { foreignOrigin } from "@/lib/origin";
import { cleanRef } from "@/lib/referral";
import { linkOrigin } from "@/lib/site";
import { activateFromSession, PRO_PLAN, recordActive, recordFromSubscription } from "@/lib/caseload";
import { plansSignInMail } from "@/lib/plansMail";
import { claimPlansSub } from "@/lib/plansClaim";
import { ANNUAL_OFFER } from "@/lib/slpAnnualOffer";

/**
 * BACK FROM STRIPE ON /plans (BUYNOW1, 25 Nov 2026; see /api/slp/checkout).
 *
 *   POST /api/slp/checkout/done { session: "cs_…" }
 *     → { ok, activated, sent }            the sign-in email went (now or before)
 *     → { ok, activated, sent: false, retry }  it did not go yet: ask again
 *
 * The checkout signed nobody in, so once Stripe says it is complete this
 * stores the plan (lib/caseload activateFromSession, the dashboard's own
 * return) and emails the clinician ONE sign-in link for that subscription
 * (lib/plansMail: "Sona Pro is on."), shared with Stripe's webhook, which
 * sends it for a buyer who never came back. A reload after it went answers
 * `sent: true` again and sends nothing. The session id is only a question to
 * ask Stripe: a checkout not made by /plans (`from: plans`), not Sona Pro or
 * not complete is refused, and nothing is sent.
 */
export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const SESSION_ID = /^cs_[A-Za-z0-9_]{10,240}$/;
const EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
const NO_STORE = { "Cache-Control": "no-store" };

function reply(body: Record<string, unknown>, status = 200): NextResponse {
  return NextResponse.json(body, { status, headers: NO_STORE });
}

function annualPending() {
  return reply({ ok: false, activated: false, pending: true, retry: true }, 409);
}

function annualEnded() {
  return reply({ ok: false, activated: false, ended: true }, 410);
}

export async function POST(req: NextRequest) {
  if (foreignOrigin(req)) return reply({ ok: false }, 403);
  const rl = await rateLimit(req, { key: "slpcheckout-done", limit: 30, windowSec: 3600, v6prefix: true });
  if (rl) return rl;
  if (!kvConfigured()) return reply({ ok: false, error: "no data store connected" }, 503);
  const key = process.env.STRIPE_SECRET_KEY;
  if (!key) return reply({ ok: false, error: "Server is missing STRIPE_SECRET_KEY." }, 500);

  let body: { session?: unknown } = {};
  try { body = (await req.json()) || {}; } catch { body = {}; }
  const sid = typeof body.session === "string" ? body.session.trim() : "";
  if (!SESSION_ID.test(sid)) return reply({ ok: false }, 400);

  const stripe = new Stripe(key);
  let email = "";
  let ref = "";
  let annual = false;
  try {
    const cs = await stripe.checkout.sessions.retrieve(sid, { expand: ["subscription"] });
    const md = cs.metadata || {};
    // `source: plans` is the first cut of this flow (#317's /api/slp/buy),
    // whose checkouts opened before this build still come back here.
    if ((md.from !== "plans" && md.source !== "plans") || md.plan !== PRO_PLAN) return reply({ ok: false }, 404);
    annual = md.offer === ANNUAL_OFFER;
    if (annual && cs.status === "expired") return annualEnded();
    if (annual && (cs.status !== "complete" || cs.payment_status !== "paid")) return annualPending();
    email = String(md.slp || "").trim().toLowerCase();
    ref = cleanRef(md.ref);
    // A checkout opened with no email (26 Nov 2026, lib/plansClaim): the
    // email is the one Stripe's page asked for, stamped on the subscription.
    if ((annual || !email) && cs.status === "complete") {
      const sub = typeof cs.subscription === "string" ? await stripe.subscriptions.retrieve(cs.subscription) : cs.subscription;
      if (annual) {
        if (sub?.status === "canceled" || sub?.status === "incomplete_expired") return annualEnded();
        if (sub?.status !== "active") return annualPending();
        if (!recordActive(recordFromSubscription(sub))) return annualEnded();
      }
      if (!email && sub) {
        const who = await claimPlansSub(stripe, sub, cs.customer_details && cs.customer_details.email);
        if (who === undefined) return reply({ ok: false, retry: true }, 502);
        email = who;
      }
    }
  } catch {
    return reply({ ok: false, retry: true }, 502);
  }
  if (!EMAIL.test(email)) return reply({ ok: false }, 404);

  let got: Awaited<ReturnType<typeof activateFromSession>>;
  try { got = await activateFromSession(email, sid, { stripe }); }
  catch { return reply({ ok: false, retry: true }, 502); }
  if (!got.activated) return reply({ ok: false, activated: false }, 409);
  // Activation re-reads Stripe after an anonymous subscription is claimed.
  if (annual && got.status !== "active") {
    return got.status === "canceled" || got.status === "incomplete_expired" ? annualEnded() : annualPending();
  }

  // ONE sign-in email a subscription, however often the page is reloaded.
  const mail = await plansSignInMail({
    email, sub: got.subId || "", trial: got.status === "trialing", ref, origin: linkOrigin(new URL(req.url).origin),
  });
  // `trial` tells the page which sale Meta hears of (StartTrial or Purchase).
  const trial = got.status === "trialing";
  if (mail === "sent" || mail === "already") return reply({ ok: true, activated: true, sent: true, trial });
  // "busy": Stripe's webhook is sending it this moment; "failed": it did not
  // go, and the next ask tries again. "off": nothing here can send it.
  return reply({ ok: true, activated: true, sent: false, retry: mail !== "off", trial });
}
