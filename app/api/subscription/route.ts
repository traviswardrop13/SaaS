import { NextRequest, NextResponse } from "next/server";
import Stripe from "stripe";
import { rateLimit } from "@/lib/rateLimit";
import { isClinicianPlan } from "@/lib/caseload";
import { kvCmd, kvConfigured } from "@/lib/slpAuth";
import { isLifetimeGrant, parentLifeKey, parentLifeRefundedKey, paymentLinkLifetime } from "@/lib/stripePurchase";
import { PLANS_KEY, appleAccess, parsePlan } from "@/lib/revenuecat";
import { addressOk } from "@/lib/report";

/** An App Store purchase RevenueCat has told us about, or null. `exp` is when it ends (0: a one payment). Never throws. */
async function revenuecatPlan(email: string): Promise<{ exp: number } | null> {
  if (!kvConfigured()) return null;
  const addr = addressOk(email);
  if (!addr) return null;
  try {
    const plan = parsePlan(await kvCmd(["HGET", PLANS_KEY, addr]));
    if (!plan || !appleAccess(plan)) return null;
    return { exp: plan.exp || 0 };
  } catch {
    return null;
  }
}

/** The page that asked. Only Sona's own addresses may read this from another host. */
function speaksonaOrigin(origin: string): boolean {
  if (origin === "capacitor://localhost" || origin === "ionic://localhost") return true;
  try {
    const u = new URL(origin);
    if (u.protocol === "http:" && u.hostname === "localhost") return true;
    return u.protocol === "https:" && (u.hostname === "speaksona.com" || u.hostname.endsWith(".speaksona.com"));
  } catch {
    return false;
  }
}

/**
 * Every answer, including a failure. no-store so an iPad cannot keep a
 * redirect or an error and show it again after a restart. CORS so a page
 * that is still on speaksona.com or www can read the app host's answer:
 * the bare domain only redirects, and that redirect's body is not JSON.
 */
function reply(req: NextRequest, body: unknown, status = 200) {
  const headers = new Headers({ "Cache-Control": "no-store" });
  const origin = req.headers.get("origin") || "";
  if (origin && speaksonaOrigin(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
    headers.set("Vary", "Origin");
  }
  return NextResponse.json(body, { status, headers });
}

const appleJson = (req: NextRequest, plan: { exp: number }) => reply(req, { ok: true, active: true, kind: "apple", exp: plan.exp || 0 });

/**
 * The webhook's refund mark for this payment.
 * `unknown` when the store did not answer: that is not "not refunded",
 * because a refunded payment must not come back while the mark cannot be read.
 */
async function lifetimeRefunded(ref: string): Promise<"yes" | "no" | "unknown"> {
  if (!ref.startsWith("pi_")) return "no";
  if (!kvConfigured()) return "unknown";
  const mark = await kvCmd(["GET", parentLifeRefundedKey(ref)]);
  if (mark === undefined) return "unknown";
  return typeof mark === "string" && mark.length > 0 ? "yes" : "no";
}

/**
 * Returns whether an email has bought Sona. Stripe is the source of truth, so
 * we don't need our own database to gate access for the MVP — the app calls
 * this to decide if a returning user is paid.
 *
 * Sona sells ONE subscription; the price and trial length live in
 * /api/checkout and lib/pricing.ts and are deliberately not restated here, so
 * this file cannot drift out of date with them. We honour any active or
 * trialing subscription — including the retired $9.99 monthly ones people
 * still hold, because retiring a plan removed it from the PURCHASE path, not
 * from the people billed on it.
 *
 * ONE-TIME ACCESS IS A GRANT THE WEBHOOK RECORDED (10 Dec 2026), not a scan
 * of Checkout Sessions. This route used to list sessions and answer a
 * lifetime kind. That scan matched paid subscription sessions too, which is
 * how a cancelled subscriber restored permanent access. It must not come
 * back. A parent who paid through the $27 payment link is unlocked because
 * /api/stripe/webhook wrote `parentlife:<email>` after the signature checked
 * out and the price, product, payment link, or metadata matched
 * (lib/stripePurchase.ts). That link does not create a subscription, and it
 * often creates no customer. When the grant was never written — the payment
 * arrived before the recorder shipped, or the event was answered before this
 * price was known — Restore also reads a Stripe customer whose metadata
 * `access` is `lifetime`, matched by that customer's email or by `paid_by`
 * (the payer, on the child's account). A refund mark on that payment is not
 * access. A missing key, with no such customer, is not access. A live
 * subscription is still the other way in, and it can still expire.
 *
 * AN APP STORE PURCHASE RevenueCat has told us about (the parent's email on
 * the message) restores the same way, as kind "apple", with the period end
 * so the phone can turn it off when that period passes. A one payment has
 * no end.
 *
 * SECURITY (interim): knowing a buyer's email is currently enough to unlock a
 * new device (review item F7). Rate-limited here to stop email enumeration /
 * Stripe-call abuse; a proper emailed one-time restore code is the real fix and
 * is queued for review.
 *
 * NOT THE CLINICIAN'S PLAN (24 Sep 2026). A clinician who bought "Sona
 * Premium for your caseload" holds a live subscription under their own
 * email, and that plan covers the families who join through their link —
 * not whichever device types that email into Restore. Their own phone has
 * its own door (a work email, or the founder's approval, via /api/slp/self);
 * restore-by-email must not be a way around it. Skipped by its metadata,
 * the stamp /api/slp/plan puts on every caseload subscription — never by
 * price or billing period, which is how a family's plan is told apart from
 * nothing at all.
 *
 * GET /api/subscription?email=foo@bar.com  ->  { ok, active, kind? }
 */
export const runtime = "nodejs";

export async function GET(req: NextRequest) {
  const limited = await rateLimit(req, { key: "subscription-lookup", limit: 8, windowSec: 60 });
  // The limit's own answer ("please slow down") has to be readable from an
  // old address too. Without these headers the browser hides it, and Restore
  // says it couldn't check instead of asking the parent to wait.
  if (limited) {
    const origin = req.headers.get("origin") || "";
    if (origin && speaksonaOrigin(origin)) {
      limited.headers.set("Access-Control-Allow-Origin", origin);
      limited.headers.set("Vary", "Origin");
    }
    limited.headers.set("Cache-Control", "no-store");
    return limited;
  }
  const email = new URL(req.url).searchParams.get("email")?.trim();
  if (!email) {
    return reply(req, { ok: false, error: "email is required" }, 400);
  }

  const key = process.env.STRIPE_SECRET_KEY;
  if (!key) {
    const apple = await revenuecatPlan(email);
    if (apple) return appleJson(req, apple);
    return reply(req, { ok: false, error: "Server is missing STRIPE_SECRET_KEY." }, 500);
  }

  const stripe = new Stripe(key);

  // The webhook's record of a one-time parent purchase. Checked before
  // Stripe so a buyer is not told "nothing here" while the store is merely
  // slow: a miss (undefined) is not the same as "no grant" (null).
  let storeMiss = false;
  if (kvConfigured()) {
    const raw = await kvCmd(["GET", parentLifeKey(email)]);
    if (raw === undefined) storeMiss = true;
    else if (isLifetimeGrant(raw)) return reply(req, { ok: true, active: true, kind: "once" });
  }

  try {
    // A live subscription, and nothing else. Interval-agnostic on
    // purpose — retiring the monthly plan removed it from the PURCHASE path,
    // not from the people still billed on it, and a `month` subscriber who
    // reinstalls must still come back paid.
    const customers = await stripe.customers.list({ email, limit: 10 });
    // Payment-link lifetime, before subscriptions: a $0 stand-in subscription
    // must not be the only way a recorded lifetime customer gets in, and a
    // refunded payment must not ride one.
    const life = await paymentLinkLifetime(stripe, email, customers.data, lifetimeRefunded);
    if (life === "yes") return reply(req, { ok: true, active: true, kind: "once" });
    for (const c of customers.data) {
      const subs = await stripe.subscriptions.list({
        customer: c.id,
        status: "all",
        limit: 10,
      });
      const active = subs.data.some((s) =>
        !isClinicianPlan(s.metadata) && (s.status === "active" || s.status === "trialing") &&
        // A complimentary subscription was only there so Restore could see a
        // payment-link purchase. Once that payment is refunded, or we cannot
        // read whether it was, it must not keep the access. A real family
        // subscription on the same address still counts.
        !((life === "refunded" || life === "unknown") && s.metadata && (s.metadata.access === "lifetime" || s.metadata.plan === "parent-lifetime-comp")));
      if (active) return reply(req, { ok: true, active: true, kind: "subscription" });
    }
    // An unreadable refund mark, or a payer search that did not answer, is
    // not "no purchase". Saying so would clear access the phone already has.
    if (life === "unknown" || storeMiss) {
      return reply(req, { ok: false, error: "Sona's purchase records didn't answer. Try again in a moment." }, 503);
    }
    const apple = await revenuecatPlan(email);
    if (apple) return appleJson(req, apple);
    return reply(req, { ok: true, active: false });
  } catch {
    const duringOutage = await revenuecatPlan(email);
    if (duringOutage) return appleJson(req, duringOutage);
    return reply(req, { ok: false, error: "Sona couldn't reach Stripe. Try again in a moment." }, 502);
  }
}
