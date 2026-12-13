import { partnerInvoice } from "@/lib/partnerInvoices";
import { recordPayment, reverseCommission } from "@/lib/partnerSales";
import { partnerOffer, partnersOn } from "@/lib/partners";
import { NextRequest, NextResponse } from "next/server";
import Stripe from "stripe";
import { kvCmd, kvConfigured, randomToken, hashToken, sendMagicEmail } from "@/lib/slpAuth";
import { proEventFor, ghlBody, ghlUrl, proProductIds, untaggedProSub, type ProEvent } from "@/lib/stripeHook";
import { PRO_PLAN, PRO_NAME, planKey } from "@/lib/caseload";
import { linkOrigin } from "@/lib/site";
import { plansSignInMail } from "@/lib/plansMail";
import { claimPlansSub, plansUnclaimed } from "@/lib/plansClaim";
import { touchReferralReward } from "@/lib/referral";
import { sendParentLifetimeMail } from "@/lib/parentWelcome";
import {
  cleanEmail, lifetimeIds, parentLifeKey, parentLifeRefKey, readLifetime, readProCheckout,
  dropParentGrant, isPromoPro, refundedPayment, saveParentGrant, sessionBuyerEmail,
} from "@/lib/stripePurchase";

/**
 * STRIPE'S WEBHOOK (STRIPEHOOK1, 17 Nov 2026; lib/stripeHook.ts says what each
 * event means). Stripe posts here when a Sona Pro subscription starts,
 * changes, is charged or ends, and Sona passes the one line that matters to
 * GoHighLevel (LEAD_WEBHOOK_URL, the same Inbound Webhook /api/lead uses).
 *
 * Set up (Travis, once): Stripe › Developers › Webhooks › Add endpoint,
 * https://app.speaksona.com/api/stripe/webhook (APPHOST1), events
 * customer.subscription.created, customer.subscription.updated,
 * customer.subscription.deleted, invoice.paid, checkout.session.completed,
 * checkout.session.async_payment_succeeded and charge.refunded; then its
 * signing secret (whsec_…) in Vercel as STRIPE_WEBHOOK_SECRET (to change it
 * without a gap, move the old one to STRIPE_WEBHOOK_SECRET_PREV first), and
 * redeploy. STRIPE_SETUP.md lists which of those a purchase login needs.
 *
 * A completed Checkout Session for the parent lifetime price (or metadata
 * plan parent-lifetime) records the grant and emails the buyer. A Sona Pro
 * Checkout that did not start from a signed-in dashboard stamps the buyer
 * and emails the same sign-in link /plans already sends. A full refund of
 * that one-time payment removes the grant.
 *
 * Answers: 200 for anything dealt with or ignored on purpose; 400 for a
 * signature that does not check out; 503 when the secret is not set, the
 * store did not answer or GoHighLevel refused (Stripe tries again for up to
 * three days, so a retry can still land). Each event acts once (its id is
 * kept 14 days). Nothing about an event is logged, and no address ever is.
 */
export const runtime = "nodejs";

const MAX_BODY = 256 * 1024;
const DAY = 86400;

/** Founder health check: presence booleans only, never values. */
export async function GET() {
  return NextResponse.json({ ok: true, service: "stripe-webhook", secret: secrets().length > 0, store: kvConfigured(), crm: !!process.env.LEAD_WEBHOOK_URL });
}

function secrets(): string[] {
  return [process.env.STRIPE_WEBHOOK_SECRET || "", process.env.STRIPE_WEBHOOK_SECRET_PREV || ""].filter((s) => s.startsWith("whsec_"));
}

const ok = (what: string) => NextResponse.json({ ok: true, [what === "sent" ? "sent" : "ignored"]: what === "sent" ? true : what });
const fail = (error: string, status: number) => NextResponse.json({ ok: false, error }, { status });

export async function POST(req: NextRequest) {
  const want = secrets();
  if (!want.length) return fail("Set STRIPE_WEBHOOK_SECRET (whsec_…) in Vercel, then redeploy.", 503);
  const len = Number(req.headers.get("content-length") || 0);
  if (len > MAX_BODY) return fail("too large", 413);
  const raw = await req.text();
  if (raw.length > MAX_BODY) return fail("too large", 413);
  const sig = req.headers.get("stripe-signature") || "";
  if (!sig) return fail("no signature", 400);

  // Checking a signature needs no API key: any client will do.
  const stripe = new Stripe(process.env.STRIPE_SECRET_KEY || "sk_unused");
  let evt: Stripe.Event | null = null;
  for (const secret of want) {
    try { evt = stripe.webhooks.constructEvent(raw, sig, secret); break; } catch { /* the next secret */ }
  }
  if (!evt) return fail("bad signature", 400);
  if (evt.livemode === false && process.env.VERCEL_ENV === "production" && process.env.STRIPE_WEBHOOK_TEST !== "1") return ok("test-mode");

  if (partnersOn() && evt.type === "invoice.paid" && !evt.account) {
    try { await partnerInvoice(evt.data.object, evt.livemode); }
    catch { return fail("partner-invoice", 503); }
    // Also run the existing clinician invoice notifications below.
  }

  // The buyer's address as the event arrived, before any stamp below writes
  // one. A dashboard checkout already has it; a payment link does not.
  const arrivedSlp = evt.type.startsWith("customer.subscription.")
    ? String(((evt.data.object as Stripe.Subscription).metadata || {}).slp || "").trim()
    : "";

  if (evt.type === "checkout.session.completed" || evt.type === "checkout.session.async_payment_succeeded") {
    return onCheckout(evt);
  }
  if (evt.type === "charge.refunded" || evt.type === "charge.dispute.created") {
    // Family access is processed independently and always goes first.
    const response = evt.type === "charge.refunded" ? await onRefund(evt) : ok("dispute");
    if (!partnersOn() || evt.account) return response;
    const charge = evt.data.object;
    const pi = typeof charge.payment_intent === "string" ? charge.payment_intent : charge.payment_intent?.id;
    if (pi) {
      try {
        // Keep cumulative refunds tax-inclusive until the original payment
        // is available. Disputes and full reversals always block all credit.
        const amount = "amount_refunded" in charge && !charge.refunded ? charge.amount_refunded : Number.MAX_SAFE_INTEGER;
        await reverseCommission(pi, amount, evt.livemode);
      } catch { return fail("partner-refund", 503); }
    }
    return response;
  }

  // GHLPRO1: a Sona Pro bought on the GoHighLevel checkout carries no Sona
  // metadata. Stamp it (the clinician's email from the Stripe customer), so
  // the dashboard, coverage and everything below read it as Sona Pro.
  let claimed = "";
  if ((evt.type === "customer.subscription.created" || evt.type === "customer.subscription.updated") &&
      untaggedProSub(evt.data.object, proProductIds())) {
    const r = await claimProSub(evt.data.object as Stripe.Subscription);
    if (r === undefined) return fail("stripe", 503);
    if (r) {
      claimed = r;
      const o = evt.data.object as Stripe.Subscription;
      o.metadata = { ...(o.metadata || {}), plan: PRO_PLAN, slp: r, source: "ghl" };
    }
  }
  if (claimed && evt.type === "customer.subscription.created") {
    await signInEmail(claimed, String((evt.data.object as Stripe.Subscription).id || ""), (evt.data.object as Stripe.Subscription).status === "trialing");
  }

  // A /plans checkout opened with no email (26 Nov 2026): stamp the owner
  // from the Stripe customer first, so everything below reads it.
  if ((evt.type === "customer.subscription.created" || evt.type === "customer.subscription.updated") &&
      plansUnclaimed((evt.data.object as Stripe.Subscription).metadata)) {
    const key = process.env.STRIPE_SECRET_KEY;
    if (!key) return fail("stripe", 503);
    const r = await claimPlansSub(new Stripe(key, { httpClient: Stripe.createFetchHttpClient() }), evt.data.object as Stripe.Subscription);
    if (r === undefined) return fail("stripe", 503);
  }

  // Refer 3 SLPs: a referred therapist's Sona Pro changed, or the referrer's
  // own did. Apply or remove the 100% coupon. A failure here does not fail
  // the webhook — the daily cron asks again — and nothing about who is logged.
  try { await touchReferralReward(evt); }
  catch (e) { console.error("[stripe webhook] referral reward:", e instanceof Error ? e.message : String(e)); }

  // BUYNOW1: a Sona Pro bought on /plans signed nobody in. Its return page
  // emails the sign-in link; this sends it for a buyer who closed Stripe
  // and never came back (lib/plansMail: one email, whichever comes first).
  // A send that did not go (or is still going, from the return page) is a
  // 503, so Stripe's retry sends it or finds it sent.
  // Only as the plan comes on: created already on, or updated from not on
  // (a card that needed a second step); never a renewal or other change.
  if (evt.type === "customer.subscription.created" || evt.type === "customer.subscription.updated") {
    const o = evt.data.object as Stripe.Subscription;
    const md = o.metadata || {};
    const who = String(md.slp || "").trim().toLowerCase();
    const on = (st: unknown) => st === "active" || st === "trialing";
    const prev = (evt.data as { previous_attributes?: { status?: unknown } }).previous_attributes;
    const cameOn = on(o.status) && (evt.type === "customer.subscription.created" || (!!prev && "status" in prev && !on(prev.status)));
    // (`source: plans` is the first cut of this flow, #317's /api/slp/buy.)
    if ((md.from === "plans" || md.source === "plans") && md.plan === PRO_PLAN && cameOn &&
        who.length <= 254 && /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(who)) {
      const mail = await plansSignInMail({ email: who, sub: String(o.id || ""), trial: o.status === "trialing", ref: md.ref, origin: linkOrigin("https://app.speaksona.com") });
      if (mail === "failed" || mail === "busy") return fail("mail", 503);
      // The checkout asked Stripe for this address a moment ago and may have
      // cached "no plan" (a minute at most): drop it, so the first sign-in
      // finds the plan.
      if (mail === "sent") await kvCmd(["DEL", planKey(who, "pro")]);
    }

    // A payment link (or any Sona Pro checkout that was not the signed-in
    // dashboard and not /plans) has the plan and not the buyer. Stamp the
    // address Stripe collected, then email the sign-in link once the plan is
    // on. /plans and GoHighLevel already emailed above; a dashboard checkout
    // arrived with the buyer set and is left alone.
    const from = md.from || "";
    const source = md.source || "";
    // /discount (and any Sona Pro carrying the $9.99 coupon) signed nobody
    // in, even when the email was already on the session. A dashboard
    // checkout has neither the coupon nor `from`.
    const promo = isPromoPro(md, o);
    if (!claimed && md.plan === PRO_PLAN && from !== "plans" && source !== "plans" && source !== "ghl" &&
        (!arrivedSlp || source === "link" || promo)) {
      const buyer = who || await customerEmail(o.customer);
      if (buyer === undefined) return fail("stripe", 503);
      if (buyer && !who) {
        const stamped = await stampProBuyer(o, buyer);
        if (stamped === undefined) return fail("stripe", 503);
        if (stamped) {
          o.metadata = { ...(o.metadata || {}), plan: PRO_PLAN, slp: buyer, source: "link" };
          await kvCmd(["DEL", planKey(buyer, "pro")]);
        }
      }
      const owner = cleanEmail((o.metadata || {}).slp);
      if (owner && cameOn && ((o.metadata || {}).source === "link" || !arrivedSlp || promo)) {
        const mail = await plansSignInMail({ email: owner, sub: String(o.id || ""), trial: o.status === "trialing", ref: md.ref, origin: linkOrigin("https://app.speaksona.com") });
        if (mail === "failed" || mail === "busy" || mail === "off") return fail("mail", 503);
      }
    }
  }

  const p = proEventFor(evt);
  if (!p) return ok("not-sona-pro");
  return notifyCrm(p, evt.id);
}

/** GoHighLevel, once per event and once per subscription start. Extracted so a payment-link Checkout can say the same thing. */
async function notifyCrm(p: ProEvent, eventId: string): Promise<NextResponse> {
  const hook = process.env.LEAD_WEBHOOK_URL;
  if (!hook) return ok("no-crm");
  if (!kvConfigured()) return fail("no data store", 503);
  const evKey = "stripe:evt:" + eventId;
  const startKey = p.event === "started" && p.sub ? "slpcrm-pro:" + p.sub : "";
  const mine = await kvCmd(["SET", evKey, "1", "NX", "EX", 14 * DAY]);
  if (mine === undefined) return fail("store", 503);
  if (mine !== "OK") return ok("duplicate");
  if (startKey) {
    const first = await kvCmd(["SET", startKey, p.plan, "NX", "EX", 365 * DAY]);
    if (first === undefined) { await kvCmd(["DEL", evKey]); return fail("store", 503); }
    if (first !== "OK") return ok("already-told");
  }
  const ctl = new AbortController();
  const fuse = setTimeout(() => ctl.abort(), 8000);
  try {
    const r = await fetch(ghlUrl(hook, p.email), {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(ghlBody(p, new Date().toISOString())),
      signal: ctl.signal,
    });
    if (!r.ok) throw new Error("crm " + r.status);
  } catch (e) {
    await kvCmd(["DEL", evKey]);
    if (startKey) await kvCmd(["DEL", startKey]);
    console.error("[stripe webhook] GoHighLevel did not take the event:", e instanceof Error ? e.message : String(e));
    return fail("crm", 503);
  } finally {
    clearTimeout(fuse);
  }
  return ok("sent");
}

function stripeClient(): Stripe | null {
  const key = process.env.STRIPE_SECRET_KEY;
  if (!key) return null;
  return new Stripe(key, { httpClient: Stripe.createFetchHttpClient() });
}

/** The Stripe customer's address, "" when there isn't one, undefined when Stripe did not answer. */
async function customerEmail(customer: unknown): Promise<string | undefined> {
  const direct = sessionBuyerEmail({ customer });
  if (direct) return direct;
  if (typeof customer !== "string" || !customer) return "";
  const stripe = stripeClient();
  if (!stripe) return undefined;
  try {
    const cust = await stripe.customers.retrieve(customer);
    if ("deleted" in cust && cust.deleted) return "";
    return cleanEmail(cust.email);
  } catch {
    return undefined;
  }
}

async function stampProBuyer(sub: Stripe.Subscription, buyer: string): Promise<true | undefined> {
  const stripe = stripeClient();
  if (!stripe || !sub.id) return undefined;
  try {
    await stripe.subscriptions.update(sub.id, { metadata: { plan: PRO_PLAN, slp: buyer, source: "link" } });
    return true;
  } catch (e) {
    console.error("[stripe webhook] could not stamp a payment-link subscription:", e instanceof Error ? e.message : String(e));
    return undefined;
  }
}

async function sessionLines(sessionId: string): Promise<unknown[] | undefined> {
  const key = process.env.STRIPE_SECRET_KEY;
  if (!key || !sessionId) return undefined;
  try {
    const r = await fetch("https://api.stripe.com/v1/checkout/sessions/" + encodeURIComponent(sessionId) + "/line_items?limit=20", {
      headers: { Authorization: "Bearer " + key },
    });
    if (!r.ok) return undefined;
    const j = (await r.json()) as { data?: unknown };
    return Array.isArray(j.data) ? j.data : [];
  } catch {
    return undefined;
  }
}

async function grantLifetime(live: boolean | undefined, session: Stripe.Checkout.Session, life: { email: string; ref: string; sessionId: string }): Promise<NextResponse> {
  let buyer = life.email;
  if (!buyer) {
    const got = await customerEmail(session.customer);
    if (got === undefined) return fail("stripe", 503);
    buyer = got;
  }
  if (!buyer) return ok("no-email");
  if (!kvConfigured()) return fail("no data store", 503);
  const saved = await saveParentGrant(kvCmd, buyer, life.ref, life.sessionId || String(session.id || ""));
  if (saved === "refunded") return ok("refunded");
  if (saved !== "saved") return fail("store", 503);
  const mail = await sendParentLifetimeMail({
    email: buyer, ref: life.ref, origin: linkOrigin("https://app.speaksona.com"), kv: kvCmd,
  });
  if (mail === "failed" || mail === "busy" || mail === "off") return fail("mail", 503);
  // A referrer can never affect buyer identity or grant access. Only read
  // the opaque reference AFTER verified lifetime access and its receipt.
  const offer = partnerOffer();
  if (offer && !offer.recurring && offer.live === live && session.payment_link === offer.id &&
      session.currency === "usd" && session.status === "complete" && session.client_reference_id &&
      session.amount_total && session.amount_total <= offer.priceCents + (session.total_details?.amount_tax || 0)) {
    try {
      await recordPayment({ ref: life.ref, buyer, reference: session.client_reference_id, live,
        gross: session.amount_total - (session.total_details?.amount_tax || 0), charged: session.amount_total,
        plan: "once", created: session.created });
    } catch { return fail("partner-sale", 503); }
  }
  return ok(mail === "sent" ? "sent" : mail);
}

async function onProCheckout(session: Stripe.Checkout.Session): Promise<NextResponse | null> {
  const pro = readProCheckout(session);
  if (!pro) return null;
  if (pro.dashboard) return ok("signed-in");
  let buyer = pro.email;
  if (!buyer) {
    const got = await customerEmail(session.customer);
    if (got === undefined) return fail("stripe", 503);
    buyer = got;
  }
  if (!buyer) return ok("no-email");
  if (!pro.sub) return fail("stripe", 503);
  if (pro.stamp) {
    const stamped = await stampProBuyer({ id: pro.sub } as Stripe.Subscription, buyer);
    if (!stamped) return fail("stripe", 503);
    await kvCmd(["DEL", planKey(buyer, "pro")]);
  }
  const mail = await plansSignInMail({
    email: buyer,
    sub: pro.sub,
    trial: session.amount_total === 0,
    ref: session.metadata?.ref,
    origin: linkOrigin("https://app.speaksona.com"),
  });
  if (mail === "failed" || mail === "busy" || mail === "off") return fail("mail", 503);
  const told = proEventFor({
    id: "checkout:" + (session.id || pro.sub),
    type: "customer.subscription.created",
    data: {
      object: {
        id: pro.sub,
        status: session.amount_total === 0 ? "trialing" : "active",
        metadata: { plan: PRO_PLAN, slp: buyer },
      },
    },
  });
  if (told) {
    const crm = await notifyCrm(told, "checkout:" + (session.id || pro.sub));
    if (crm.status >= 500) return crm;
  }
  return ok(mail === "sent" ? "sent" : "already");
}

async function onCheckout(evt: Stripe.Event): Promise<NextResponse> {
  const session = evt.data.object as Stripe.Checkout.Session;
  let life = readLifetime(session, lifetimeIds());
  if (life.kind === "lines") {
    const lines = await sessionLines(life.sessionId);
    if (!lines) return fail("stripe", 503);
    life = readLifetime({ ...session, line_items: { data: lines } }, lifetimeIds());
  }
  if (life.kind === "yes") return grantLifetime(evt.account ? undefined : evt.livemode, session, life);
  const pro = await onProCheckout(session);
  if (pro) return pro;
  return ok("not-ours");
}

async function onRefund(evt: Stripe.Event): Promise<NextResponse> {
  const ref = refundedPayment(evt.data.object);
  if (!ref) return ok("not-ours");
  if (!kvConfigured()) return fail("no data store", 503);
  const dropped = await dropParentGrant(kvCmd, ref);
  if (dropped === "failed") return fail("store", 503);
  return ok(dropped === "noted" ? "refunded" : dropped);
}

/**
 * Stamp a GoHighLevel-sold Sona Pro subscription with Sona's metadata.
 * Answers the clinician's email, "" when the customer has no usable email
 * (nothing to unlock), or undefined when Stripe did not answer (a 503, so
 * Stripe tries again). Safe to repeat: the same stamp is written again.
 */
async function claimProSub(sub: Stripe.Subscription): Promise<string | "" | undefined> {
  const key = process.env.STRIPE_SECRET_KEY;
  if (!key || !sub.id) return undefined;
  const stripe = new Stripe(key, { httpClient: Stripe.createFetchHttpClient() });
  try {
    let email = "";
    const c = sub.customer as unknown;
    if (c && typeof c === "object" && typeof (c as { email?: unknown }).email === "string") email = String((c as { email: string }).email);
    else if (typeof c === "string") {
      const cust = await stripe.customers.retrieve(c);
      if (!("deleted" in cust && cust.deleted)) email = String((cust as Stripe.Customer).email || "");
    }
    email = email.trim().toLowerCase();
    if (email.length > 254 || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return "";
    await stripe.subscriptions.update(sub.id, { metadata: { plan: PRO_PLAN, slp: email, source: "ghl" } });
    // The dashboard may have cached "no plan" a moment ago (a minute at most);
    // drop it so the clinician is let in on their first sign-in.
    await kvCmd(["DEL", planKey(email, "pro")]);
    return email;
  } catch (e) {
    console.error("[stripe webhook] could not claim a Sona Pro subscription:", e instanceof Error ? e.message : String(e));
    return undefined;
  }
}

/**
 * The GoHighLevel checkout signs nobody in, so the clinician is emailed a
 * sign-in link once per subscription (`slpghlmail:<sub>`). A failure never
 * fails the webhook: they can still sign in at /slp-login.html.
 */
async function signInEmail(email: string, sub: string, trial: boolean): Promise<void> {
  try {
    if (!sub || (await kvCmd(["SET", "slpghlmail:" + sub, "1", "NX", "EX", 30 * DAY])) !== "OK") return;
    const token = randomToken();
    if ((await kvCmd(["SET", "slptok:" + hashToken(token), email, "EX", 900])) !== "OK") return;
    const link = linkOrigin("https://app.speaksona.com") + "/api/slp/auth/verify?token=" + encodeURIComponent(token);
    await sendMagicEmail(email, link, "", { started: { name: PRO_NAME, trial } });
  } catch { /* they can still sign in by email at /slp-login.html */ }
}
