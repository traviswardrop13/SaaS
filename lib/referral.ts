import crypto from "node:crypto";
import Stripe from "stripe";
import { kvCmd, replaceSlpAccount } from "@/lib/slpAuth";
import { currentPlan, type Kv, type PlanOpts } from "@/lib/caseload";

// Historical therapist-to-therapist links and founder reports only. The old
// threshold is a reporting detail. We never award or remove discounts,
// and a family's activity or purchases cannot count as referrals.
export const REFERRAL_FREE_AT = 3;
export const REFERRAL_COUPON = "sona-pro-refer-3";
export const REF_RE = /^[a-z0-9]{8}$/;
const ALPHA = "abcdefghjkmnpqrstuvwxyz23456789";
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

function stripeClient(given?: Stripe | null): Stripe | null {
  if (given) return given;
  const key = process.env.STRIPE_SECRET_KEY;
  return key ? new Stripe(key) : null;
}
