import type Stripe from "stripe";
import { BF_COUPON, BF_MONTHS, BF_OFF_CENTS, BF_PRICE, PRO_PER, PRO_PRICE } from "@/lib/caseload";

/**
 * REDEMPTION WEEKEND (10 Dec 2026). A second chance at the Black Friday
 * price for speech therapists who missed it: Sona Pro at $9.99 a month for
 * the first 3 months, then the regular $19.99. It ends Sunday 13 Dec 2026
 * at 11:59 PM in Boise (MST, UTC-7).
 *
 * Only a checkout that asks for DISCOUNT_OFFER gets it. /plans and the
 * ordinary Sona Pro checkout keep the 14-day trial and $19.99, whatever
 * the date. After DISCOUNT_ENDS_AT the server refuses the offer, so a
 * stale page cannot open the discounted checkout.
 *
 * The coupon Black Friday used is `sona-pro-bf-2026` ($10 off, repeating,
 * 3 months). Checkout applies that coupon when Stripe still calls it
 * valid. Stripe will not move a coupon's redeem_by, and that coupon's
 * redeem_by is the Black Friday end, so once Stripe marks it invalid a
 * checkout cannot attach it. Deleting it would risk the subscriptions
 * that already redeemed it, and the id cannot be reused. The fallback
 * coupon is the same $10 off for 3 months, redeemable only until this
 * deadline, and only then.
 */
export const DISCOUNT_OFFER = "discount-2026";
/** Sunday 13 Dec 2026, 11:59 PM in Boise (MST, UTC-7): 06:59 UTC on Monday 14 Dec. */
export const DISCOUNT_ENDS_AT = Date.UTC(2026, 11, 14, 6, 59, 0);
/** The Black Friday coupon. Applied when Stripe still calls it valid. */
export const DISCOUNT_COUPON = BF_COUPON;
/** Same $10 off for 3 months, used only when DISCOUNT_COUPON will not redeem. */
export const DISCOUNT_FALLBACK_COUPON = "sona-pro-discount-2026";

export function discountOn(now: number = Date.now()): boolean {
  return now < DISCOUNT_ENDS_AT;
}

/** Said beside Stripe's button. Charged today: this price has no free trial. */
export function discountTerms(): string {
  return BF_PRICE + " a month for your first " + BF_MONTHS + " months, then " + PRO_PRICE + " " + PRO_PER +
    ". Charged today and every month until you cancel. Cancel anytime: your families keep every game to the end of the month you paid for.";
}

function sameDeal(c: Stripe.Coupon | null | undefined): boolean {
  return !!(c && c.valid && c.amount_off === BF_OFF_CENTS && c.currency === "usd" &&
    c.duration === "repeating" && c.duration_in_months === BF_MONTHS);
}

function missing(e: unknown): boolean {
  return !!e && (e as { code?: string }).code === "resource_missing";
}

function already(e: unknown): boolean {
  return !!e && (e as { code?: string }).code === "resource_already_exists";
}

async function makeCoupon(stripe: Stripe, id: string): Promise<Stripe.Coupon> {
  // Stripe refuses a coupon name over 40 characters (25 Nov 2026). This one is 30.
  return stripe.coupons.create({
    id,
    name: "Redemption: " + BF_PRICE + " for " + BF_MONTHS + " months",
    amount_off: BF_OFF_CENTS,
    currency: "usd",
    duration: "repeating",
    duration_in_months: BF_MONTHS,
    redeem_by: Math.floor(DISCOUNT_ENDS_AT / 1000),
  });
}

/**
 * The coupon id to put on this checkout, or "" when neither coupon can be
 * redeemed. The caller must not open a full-price checkout in that case:
 * the page promised $9.99.
 */
export async function ensureDiscountCoupon(stripe: Stripe): Promise<string> {
  try {
    const c = await stripe.coupons.retrieve(DISCOUNT_COUPON);
    if (sameDeal(c)) return c.id;
  } catch (e) {
    if (!missing(e)) throw e;
    try {
      return (await makeCoupon(stripe, DISCOUNT_COUPON)).id;
    } catch (e2) {
      if (!already(e2)) throw e2;
      const c = await stripe.coupons.retrieve(DISCOUNT_COUPON);
      if (sameDeal(c)) return c.id;
    }
  }
  try {
    const c = await stripe.coupons.retrieve(DISCOUNT_FALLBACK_COUPON);
    return sameDeal(c) ? c.id : "";
  } catch (e) {
    if (!missing(e)) throw e;
  }
  try {
    return (await makeCoupon(stripe, DISCOUNT_FALLBACK_COUPON)).id;
  } catch (e) {
    if (!already(e)) throw e;
    const c = await stripe.coupons.retrieve(DISCOUNT_FALLBACK_COUPON);
    return sameDeal(c) ? c.id : "";
  }
}
