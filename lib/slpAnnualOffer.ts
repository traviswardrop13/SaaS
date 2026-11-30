import type Stripe from "stripe";

export const ANNUAL_OFFER = "cyber-annual-2026";
export const ANNUAL_RENEWAL_CENTS = 14999;
export const ANNUAL_FIRST_CENTS = 7999;
export const ANNUAL_OFF_CENTS = ANNUAL_RENEWAL_CENTS - ANNUAL_FIRST_CENTS;
// Sunday, December 6 at 11:59 p.m. Central Standard Time.
export const ANNUAL_OFFER_ENDS_AT = Date.UTC(2026, 11, 7, 5, 59);

const CHECKOUT_SECONDS = 35 * 60;
const REDEMPTION_GRACE_SECONDS = 40 * 60;
const usd = (cents: number) => "$" + (cents / 100).toFixed(2);
const couponName = `Cyber Monday: $${ANNUAL_OFF_CENTS / 100} off first year`;
const terms = `${usd(ANNUAL_FIRST_CENTS)} charged today for your first year of Sona Pro. ` +
  `Renews at ${usd(ANNUAL_RENEWAL_CENTS)} each year until you cancel. Cancel anytime. ` +
  "Your access continues through the period you paid for.";

function annualCheckoutConfigured(): boolean {
  const price = process.env.STRIPE_PRICE_ID_SLP_PRO_ANNUAL || "";
  const key = process.env.STRIPE_SECRET_KEY || "";
  return /^price_[A-Za-z0-9]+$/.test(price) && !!key &&
    (process.env.VERCEL_ENV !== "preview" || /^(sk|rk)_test_/.test(key));
}

export function annualOfferOpen(now = Date.now()): boolean {
  return now < ANNUAL_OFFER_ENDS_AT && annualCheckoutConfigured();
}

function correctAnnualPrice(price: Stripe.Price, priceId: string): price is Stripe.Price & { product: string } {
  return price.id === priceId && price.active && price.currency === "usd" && price.type === "recurring" &&
    price.unit_amount === ANNUAL_RENEWAL_CENTS && price.billing_scheme === "per_unit" &&
    price.recurring?.interval === "year" && price.recurring.interval_count === 1 &&
    price.recurring.usage_type === "licensed" && !price.transform_quantity && typeof price.product === "string";
}

async function annualCoupon(stripe: Stripe, product: string): Promise<string> {
  const endSeconds = Math.floor(ANNUAL_OFFER_ENDS_AT / 1000);
  const id = `sona-pro-${ANNUAL_OFFER}-${ANNUAL_OFF_CENTS}-${endSeconds}`;
  const redeemBy = endSeconds + REDEMPTION_GRACE_SECONDS;
  const retrieve = () => stripe.coupons.retrieve(id, { expand: ["applies_to"] });
  let coupon: Stripe.Coupon;
  try {
    coupon = await retrieve();
  } catch (error) {
    if ((error as { code?: string } | null)?.code !== "resource_missing") throw error;
    try {
      coupon = await stripe.coupons.create({
        id, name: couponName, amount_off: ANNUAL_OFF_CENTS, currency: "usd", duration: "once",
        redeem_by: redeemBy, applies_to: { products: [product] }, expand: ["applies_to"],
      });
    } catch (createError) {
      if ((createError as { code?: string } | null)?.code !== "resource_already_exists") throw createError;
      coupon = await retrieve();
    }
  }
  const products = coupon.applies_to?.products;
  if (coupon.id !== id || !coupon.valid || coupon.amount_off !== ANNUAL_OFF_CENTS ||
      coupon.currency !== "usd" || coupon.duration !== "once" || coupon.redeem_by !== redeemBy ||
      products?.length !== 1 || products[0] !== product) {
    throw new Error("Sona Pro annual discount is unavailable.");
  }
  return coupon.id;
}

export async function annualOfferCheckout(stripe: Stripe) {
  const priceId = process.env.STRIPE_PRICE_ID_SLP_PRO_ANNUAL;
  if (!priceId || !annualOfferOpen()) throw new Error("The annual offer is closed.");

  const price = await stripe.prices.retrieve(priceId);
  if (!correctAnnualPrice(price, priceId)) throw new Error("Sona Pro annual price is unavailable.");
  const coupon = await annualCoupon(stripe, price.product);
  const now = Date.now();
  if (!annualOfferOpen(now)) throw new Error("The annual offer is closed.");

  return {
    line_items: [{ price: priceId, quantity: 1 }],
    discounts: [{ coupon }],
    custom_text: { submit: { message: terms } },
    expires_at: Math.floor(now / 1000) + CHECKOUT_SECONDS,
  } satisfies Pick<Stripe.Checkout.SessionCreateParams, "line_items" | "discounts" | "custom_text" | "expires_at">;
}
