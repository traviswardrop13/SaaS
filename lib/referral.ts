import crypto from "node:crypto";
import Stripe from "stripe";
import { kvCmd, replaceSlpAccount } from "@/lib/slpAuth";
import { currentPlan, isPlanFor, PRO_PLAN, type Kv, type PlanOpts } from "@/lib/caseload";

/**
 * REFER 3 SLPs, GET SONA PRO FREE (10 Dec 2026). Travis: SLPs feel weird
 * earning money off their friends, so the cash program is gone. A clinician
 * shares one link. When 3 or more speech therapists who signed up through
 * it have an active, paid (not a free trial) Sona Pro subscription, the
 * referrer's own Sona Pro is free for as long as at least 3 keep paying.
 *
 * THE OLD PROGRAM paid $8 a month per paying therapist, by hand, from
 * /leads.html. Nothing in the store is a balance or a payout: the dollar
 * figure was paying × 800, computed when the page loaded. This change stops
 * computing it. It does not delete a relationship, a code, or a referrer,
 * and it does not refund, credit, or zero anything in Stripe. Anyone Travis
 * still owes under the old program is a hand payment he already tracked;
 * there is no ledger here to pay down or to keep accruing.
 *
 * THERAPIST TO THERAPIST ONLY. A referred clinician counts when their own
 * Sona Pro subscription is Stripe status `active` (the trial has ended and
 * the subscription is paid, including one set to cancel at the period's
 * end — Stripe keeps that `active` until the paid month runs out).
 * Trialing, past_due, cancelled, and ended do not count. An owned Sona
 * Clinic plan does not count: the promise is paying Sona Pro. Nothing a
 * family does is ever read, so a clinician still cannot earn on their own
 * caseload.
 *
 * THE FREE MONTHS ARE A STRIPE COUPON, not a second price. `sona-pro-refer-3`
 * is 100% off, forever, made the first time someone qualifies
 * (ensureReferralCoupon — the same lazy create as the Black Friday coupon).
 * It is applied to the referrer's own Sona Pro subscription, and taken off
 * again if the count drops below 3. Other discounts on that subscription
 * (a Black Friday coupon still in its three months) stay. proration_behavior
 * is `none`: the next invoice is $0, or full price again, with no mid-cycle
 * credit and no surprise charge the day a friend cancels. A subscription
 * that is not trialing, active, past_due, or unpaid is left alone (a
 * cancelled one cannot be updated). Re-checked from Stripe's subscription
 * webhooks and the daily cron.
 *
 * - Each account gets one code (`refCode` on the account, `slpref:<code>` →
 *   email), made the first time its dashboard asks. The link is
 *   app.speaksona.com/?ref=<code>.
 * - The plans page keeps the code for 60 days and sends it with the sign-up.
 *   Only a BRAND-NEW account takes it (`referredBy`, set once, at creation,
 *   lib/slpSignIn finishSignIn), never an existing one, never your own.
 */
export const REFERRAL_FREE_AT = 3;
/** The coupon's id in Stripe, made by ensureReferralCoupon the first time someone qualifies. */
export const REFERRAL_COUPON = "sona-pro-refer-3";
export const REF_RE = /^[a-z0-9]{8}$/;
const ALPHA = "abcdefghjkmnpqrstuvwxyz23456789";
/** A cancelled subscription cannot take a discount. These four can. */
const OPENABLE = new Set(["active", "trialing", "past_due", "unpaid"]);

export const refKey = (code: string) => "slpref:" + code;
export const referredKey = (email: string) => "slpreferred:" + email.trim().toLowerCase();
export const REFERRERS = "slpreferrers";
/** This clinician's own Sona Pro is free right now (the referral coupon is on it). */
export const compKey = (email: string) => "slpreffree:" + email.trim().toLowerCase();
/** Where the daily check stopped, so the next run continues instead of repeating the front of the list. */
const SYNC_AT = "slpref-sync-at";

export function cleanRef(v: unknown): string {
  const s = typeof v === "string" ? v.trim().toLowerCase() : "";
  return REF_RE.test(s) ? s : "";
}

function makeCode(): string {
  let out = "";
  for (let i = 0; i < 8; i++) out += ALPHA[crypto.randomInt(0, ALPHA.length)];
  return out;
}

/** This account's code, made once. "" when the store did not answer. */
export async function refCodeFor(email: string, kv: Kv = kvCmd): Promise<string> {
  const acctKey = "slpacct:" + email;
  for (let attempt = 0; attempt < 3; attempt++) {
    const raw = await kv(["GET", acctKey]);
    if (typeof raw !== "string") return "";
    let acct: Record<string, unknown>;
    try { acct = JSON.parse(raw); } catch { return ""; }
    if (typeof acct.refCode === "string" && REF_RE.test(acct.refCode)) return acct.refCode;
    const code = makeCode();
    if ((await kv(["SET", refKey(code), email, "NX"])) !== "OK") continue;
    if ((await replaceSlpAccount(acctKey, raw, { ...acct, refCode: code })) === "OK") return code;
    await kv(["DEL", refKey(code)]);
  }
  return "";
}

/** Who a code belongs to, unless it is the new account's own. */
export async function referrerFor(ref: string, newEmail: string, kv: Kv = kvCmd): Promise<string> {
  const code = cleanRef(ref);
  if (!code) return "";
  const who = await kv(["GET", refKey(code)]);
  if (typeof who !== "string" || !who) return "";
  return who.toLowerCase() === newEmail.toLowerCase() ? "" : who;
}

/** Remember the link between the two, once the new account exists. */
export async function recordReferral(referrer: string, newEmail: string, kv: Kv = kvCmd): Promise<void> {
  await kv(["SADD", referredKey(referrer), newEmail]);
  await kv(["SADD", REFERRERS, referrer]);
}

export type ReferralStats = {
  signedUp: number;
  trialing: number;
  paying: number;
  /** How many paying Sona Pros it takes. Always 3. */
  need: number;
  /** True when at least `need` referred SLPs have an active, paid Sona Pro. */
  free: boolean;
  /** "2 of 3 paying", or "Sona Pro is free" once they are there. */
  progress: string;
  /**
   * False when the list of referrals, or one of their plans, did not answer.
   * A billing change must not treat that as "nobody is paying".
   */
  complete: boolean;
};

export function referralProgress(paying: number): string {
  if (paying >= REFERRAL_FREE_AT) return "Sona Pro is free";
  return paying + " of " + REFERRAL_FREE_AT + " paying";
}

const emptyStats = (complete: boolean): ReferralStats => ({
  signedUp: 0, trialing: 0, paying: 0, need: REFERRAL_FREE_AT, free: false,
  progress: referralProgress(0), complete,
});

/**
 * True when this subscription carries the referral coupon (100% off, so
 * they are not paying). undefined when the discounts could not be read:
 * the caller must not treat that as "not free" and then take a coupon away.
 */
async function compedSub(stripe: Stripe, subId: string): Promise<boolean | undefined> {
  try {
    const sub = await stripe.subscriptions.retrieve(subId, { expand: ["discounts"] });
    const list = (Array.isArray(sub.discounts) ? sub.discounts : []) as (string | DiscountLike)[];
    if (list.some((d) => typeof d === "string")) return undefined;
    return list.some((d) => couponOf(d) === REFERRAL_COUPON);
  } catch {
    return undefined;
  }
}

/**
 * What the referrer's link has brought in. "Paying" is a referred
 * clinician's own Sona Pro in status `active`, and not itself free from
 * this reward: three friends who pay nothing do not make yours free.
 * `complete` is false when the list or a plan did not answer. The page
 * can skip a row; a billing change must not.
 */
export async function referralStats(email: string, opts: PlanOpts = {}): Promise<ReferralStats> {
  const kv = opts.kv ?? kvCmd;
  const raw = await kv(["SMEMBERS", referredKey(email)]);
  // undefined is "the store did not answer", not "nobody". An empty list is [].
  if (raw === undefined) return emptyStats(false);
  const all = Array.isArray(raw) ? (raw as unknown[]).filter((m): m is string => typeof m === "string") : [];
  const members = all.slice(0, 300);
  let trialing = 0, paying = 0, complete = all.length <= 300;
  const stripe = opts.force ? stripeClient(opts.stripe) : null;
  for (const m of members) {
    try {
      const rec = await currentPlan(m, { ...opts, kind: "pro" });
      if (rec && rec.status === "active") {
        const marked = await kv(["GET", compKey(m)]);
        if (marked === undefined) { complete = false; continue; }
        let free = marked === "1";
        // A fresh read sees a coupon the mark does not know about yet.
        if (stripe && rec.sub) {
          const live = await compedSub(stripe, rec.sub);
          if (live === undefined) { complete = false; continue; }
          free = live;
          await kv(live ? ["SET", compKey(m), "1"] : ["DEL", compKey(m)]);
        }
        if (!free) paying++;
      } else if (rec && rec.status === "trialing") trialing++;
    } catch { complete = false; }
  }
  return {
    signedUp: complete ? all.length : members.length,
    trialing,
    paying,
    need: REFERRAL_FREE_AT,
    free: paying >= REFERRAL_FREE_AT,
    progress: referralProgress(paying),
    complete,
  };
}

/**
 * The words beside Stripe's pay button when this clinician already has 3
 * paying referrals, so the page does not promise a charge the coupon takes
 * to zero.
 */
export function referralFreeTerms(price: string, per: string, trialDays: number, trial: boolean): string {
  const back = "If fewer than " + REFERRAL_FREE_AT + " are paying, it is " + price + " " + per + ".";
  return trial
    ? "No charge today. Your Sona Pro is free while at least " + REFERRAL_FREE_AT + " speech therapists you referred keep paying. " + back + " Cancel before the " + trialDays + "-day free trial ends and you pay nothing."
    : "Your Sona Pro is free while at least " + REFERRAL_FREE_AT + " speech therapists you referred keep paying. " + back + " Cancel anytime.";
}

type StripeErr = { code?: string };

/**
 * The 100%-off coupon, made in Stripe the first time a referrer qualifies.
 * "" when a coupon with this id exists but is not 100% off forever (we will
 * not pretend a different coupon is this one, and we will not overwrite it).
 * Anything else Stripe says is thrown; the caller then leaves the
 * subscription at its price.
 */
export async function ensureReferralCoupon(stripe: Stripe): Promise<string> {
  const ok = (c: Stripe.Coupon | null | undefined) =>
    !!(c && c.valid && c.percent_off === 100 && c.duration === "forever");
  try {
    const c = await stripe.coupons.retrieve(REFERRAL_COUPON);
    if (ok(c)) return c.id;
    console.error("[referral] coupon " + REFERRAL_COUPON + " is not 100% off forever");
    return "";
  } catch (e) {
    if (!e || (e as StripeErr).code !== "resource_missing") throw e;
  }
  try {
    // Stripe refuses a coupon name over 40 characters. This one is 29.
    const made = await stripe.coupons.create({
      id: REFERRAL_COUPON,
      name: "Refer 3 SLPs: Sona Pro free",
      percent_off: 100,
      duration: "forever",
    });
    return ok(made) ? made.id : "";
  } catch (e) {
    if (!e || (e as StripeErr).code !== "resource_already_exists") throw e;
    const c = await stripe.coupons.retrieve(REFERRAL_COUPON);
    if (ok(c)) return c.id;
    console.error("[referral] coupon " + REFERRAL_COUPON + " is not 100% off forever");
    return "";
  }
}

/**
 * The coupon id to put on a Sona Pro checkout this clinician is opening,
 * or "" when they are not at 3 yet (or Stripe could not be asked). A
 * failure never blocks the checkout: the webhook and the daily cron apply
 * the coupon once the subscription exists. The first invoice of a checkout
 * opened with no email cannot be known here, so that one may be full price
 * and the invoices after it free.
 */
export async function referralCheckoutCoupon(email: string, stripe: Stripe, opts: PlanOpts = {}): Promise<string> {
  try {
    // Fresh from Stripe. A ten-minute mirror can still say "on trial" after
    // the third therapist has paid, and this invoice is the one a later
    // coupon does not refund.
    const stats = await referralStats(email, { ...opts, stripe, force: true });
    if (!stats.complete || !stats.free) return "";
    return await ensureReferralCoupon(stripe);
  } catch (e) {
    console.error("[referral] checkout coupon:", e instanceof Error ? e.message : String(e));
    return "";
  }
}

type DiscountLike = {
  id?: string;
  source?: { coupon?: string | { id?: string } | null };
  coupon?: string | { id?: string } | null;
};

function couponOf(d: string | DiscountLike): string {
  if (!d || typeof d === "string") return "";
  const from = (v: string | { id?: string } | null | undefined) =>
    typeof v === "string" ? v : v && typeof v === "object" && typeof v.id === "string" ? v.id : "";
  return from(d.source?.coupon) || from(d.coupon);
}

export type ReferralSync = ReferralStats & {
  action: "applied" | "removed" | "already" | "no-stripe" | "no-subscription" | "coupon-unavailable" | "unexpanded" | "incomplete";
};

async function rememberFree(email: string, has: boolean, kv: Kv): Promise<void> {
  await kv(has ? ["SET", compKey(email), "1"] : ["DEL", compKey(email)]);
}

function stripeClient(given?: Stripe | null): Stripe | null {
  if (given) return given;
  const key = process.env.STRIPE_SECRET_KEY;
  return key ? new Stripe(key) : null;
}

/**
 * Put the free coupon on this clinician's own Sona Pro, or take it off,
 * so the subscription matches the count. Safe to run again: a subscription
 * already in the right state is not written. Other discounts stay.
 * `force` so a trial that just turned into a payment is not hidden behind
 * the ten-minute mirror.
 */
export async function syncReferralReward(email: string, opts: PlanOpts = {}): Promise<ReferralSync> {
  const who = email.trim().toLowerCase();
  const kv = opts.kv ?? kvCmd;
  const stats = await referralStats(who, { ...opts, kv, force: true });
  const base = (action: ReferralSync["action"]): ReferralSync => ({ ...stats, action });
  // A missing list or a failed plan read is not "under 3". Leave the coupon.
  if (!stats.complete && !stats.free) return base("incomplete");
  const stripe = stripeClient(opts.stripe);
  if (!stripe) return base("no-stripe");
  const plan = await currentPlan(who, { ...opts, stripe, kind: "pro", force: true });
  if (!plan?.sub || !OPENABLE.has(plan.status)) return base("no-subscription");
  let sub: Stripe.Subscription;
  try {
    sub = await stripe.subscriptions.retrieve(plan.sub, { expand: ["discounts"] });
  } catch (e) {
    if ((e as StripeErr).code === "resource_missing") return base("no-subscription");
    throw e;
  }
  if (!isPlanFor(sub, who, "pro") || !OPENABLE.has(String(sub.status || ""))) return base("no-subscription");
  const list = (Array.isArray(sub.discounts) ? sub.discounts : []) as (string | DiscountLike)[];
  // An id we did not expand could be the referral coupon or a Black Friday
  // one. Replacing the list without knowing would drop the one we cannot see.
  if (list.some((d) => typeof d === "string")) return base("unexpanded");
  const has = list.some((d) => couponOf(d) === REFERRAL_COUPON);
  if (stats.free === has) {
    await rememberFree(who, has, kv);
    return base("already");
  }
  const keep = list
    .filter((d): d is DiscountLike => typeof d !== "string" && !!d.id && couponOf(d) !== REFERRAL_COUPON)
    .map((d) => ({ discount: d.id as string }));
  if (stats.free) {
    const coupon = await ensureReferralCoupon(stripe);
    if (!coupon) return base("coupon-unavailable");
    await stripe.subscriptions.update(sub.id, {
      discounts: [...keep, { coupon }],
      proration_behavior: "none",
    });
    await rememberFree(who, true, kv);
    return base("applied");
  }
  await stripe.subscriptions.update(sub.id, {
    // "" clears. An empty array would leave the discounts as they are.
    discounts: keep.length ? keep : "",
    proration_behavior: "none",
  });
  await rememberFree(who, false, kv);
  return base("removed");
}

/**
 * A Sona Pro subscription changed. Re-check the clinician who referred this
 * one, and this clinician too if their own link has ever referred anyone
 * (their plan may have just started, which is when the free coupon can go
 * on). Anyone else is left alone. A store that did not answer is skipped;
 * the daily cron asks again.
 */
export async function touchReferralReward(evt: unknown, opts: PlanOpts = {}): Promise<void> {
  const e = evt && typeof evt === "object" ? evt as { type?: unknown; data?: { object?: unknown } } : {};
  const type = typeof e.type === "string" ? e.type : "";
  if (type !== "customer.subscription.created" && type !== "customer.subscription.updated" && type !== "customer.subscription.deleted") return;
  const sub = e.data?.object && typeof e.data.object === "object" ? e.data.object as { metadata?: { plan?: unknown; slp?: unknown } } : {};
  const md = sub.metadata || {};
  if (md.plan !== PRO_PLAN) return;
  const email = typeof md.slp === "string" ? md.slp.trim().toLowerCase() : "";
  if (!email || email.length > 254 || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return;
  const kv = opts.kv ?? kvCmd;
  const raw = await kv(["GET", "slpacct:" + email]);
  if (raw === undefined) return;
  let referredBy = "";
  if (typeof raw === "string") {
    try {
      const acct = JSON.parse(raw) as { referredBy?: unknown };
      if (typeof acct.referredBy === "string") referredBy = acct.referredBy.trim().toLowerCase();
    } catch { /* an unreadable account is not a referral */ }
  }
  const member = await kv(["SISMEMBER", REFERRERS, email]);
  // Their own coupon first, so the person who referred them counts it on this same event.
  if (member === 1 || member === "1") {
    try { await syncReferralReward(email, { ...opts, kv }); }
    catch (err) { console.error("[referral] could not sync a reward:", err instanceof Error ? err.message : String(err)); }
  }
  if (referredBy && referredBy !== email) {
    try { await syncReferralReward(referredBy, { ...opts, kv }); }
    catch (err) { console.error("[referral] could not sync a reward:", err instanceof Error ? err.message : String(err)); }
  }
}

/**
 * Every clinician whose link has brought someone in, until `deadline`
 * (ms). The daily cron's safety net for a webhook Stripe could not deliver.
 */
export async function syncAllReferralRewards(opts: PlanOpts & { deadline?: number } = {}): Promise<{ checked: number; applied: number; removed: number; skipped: number }> {
  const kv = opts.kv ?? kvCmd;
  const raw = await kv(["SMEMBERS", REFERRERS]);
  const who = Array.isArray(raw)
    ? (raw as unknown[]).filter((m): m is string => typeof m === "string").map((m) => m.trim().toLowerCase()).sort()
    : [];
  const out = { checked: 0, applied: 0, removed: 0, skipped: 0 };
  if (!who.length) return out;
  // Stable order, then a saved stop, so a run that runs out of time continues
  // tomorrow instead of checking the same people and never reaching the rest.
  const saved = await kv(["GET", SYNC_AT]);
  let start = 0;
  if (typeof saved === "string" && saved) {
    const at = who.findIndex((e) => e > saved);
    start = at === -1 ? 0 : at;
  }
  let i = start;
  for (; i < who.length; i++) {
    if (opts.deadline && Date.now() > opts.deadline) break;
    const email = who[i];
    out.checked++;
    try {
      const r = await syncReferralReward(email, { ...opts, kv });
      if (r.action === "applied") out.applied++;
      else if (r.action === "removed") out.removed++;
      else out.skipped++;
    } catch (err) {
      out.skipped++;
      console.error("[referral] could not sync a reward:", err instanceof Error ? err.message : String(err));
    }
  }
  if (i >= who.length) await kv(["DEL", SYNC_AT]);
  else if (i > start) await kv(["SET", SYNC_AT, who[i - 1]]);
  return out;
}
