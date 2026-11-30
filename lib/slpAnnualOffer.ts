import type Stripe from "stripe";

export const ANNUAL_OFFER = "cyber-annual-2026";
export const ANNUAL_FIRST_CENTS = 7999;
export const ANNUAL_RENEWAL_CENTS = 14999;
export const ANNUAL_OFF_CENTS = ANNUAL_RENEWAL_CENTS - ANNUAL_FIRST_CENTS;

const CHECKOUT_SECONDS = 35 * 60;
const REDEMPTION_GRACE_SECONDS = 40 * 60;
const couponName = "Cyber Monday: $70 off first year";
const terms = "$79.99 charged today for your first year of Sona Pro. Renews at $149.99 each year until you cancel. Cancel anytime. Your access continues through the period you paid for.";

export function annualOfferDeadline(): number | null {
  const value = process.env.SONA_SLP_ANNUAL_END_ISO || "";
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2})$/.test(value)) return null;
  const end = Date.parse(value);
  return Number.isFinite(end) ? end : null;
}

export function annualCheckoutConfigured(): boolean {
  const price = process.env.STRIPE_PRICE_ID_SLP_PRO_ANNUAL || "";
  const key = process.env.STRIPE_SECRET_KEY || "";
  return /^price_[A-Za-z0-9]+$/.test(price) && !!key && annualOfferDeadline() !== null &&
    (process.env.VERCEL_ENV !== "preview" || /^(sk|rk)_test_/.test(key));
}

export function annualOfferOpen(now = Date.now()): boolean {
  const deadline = annualOfferDeadline();
  return deadline !== null && now < deadline && annualCheckoutConfigured();
}

function correctAnnualPrice(price: Stripe.Price, priceId: string): price is Stripe.Price & { product: string } {
  return price.id === priceId && price.active && price.currency === "usd" && price.type === "recurring" &&
    price.unit_amount === ANNUAL_RENEWAL_CENTS && price.billing_scheme === "per_unit" &&
    price.recurring?.interval === "year" && price.recurring.interval_count === 1 &&
    price.recurring.usage_type === "licensed" && !price.transform_quantity && typeof price.product === "string";
}

async function annualCoupon(stripe: Stripe, product: string, deadline: number): Promise<string> {
  const endSeconds = Math.floor(deadline / 1000);
  const id = `sona-pro-${ANNUAL_OFFER}-${endSeconds}`;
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
  const deadline = annualOfferDeadline();
  const priceId = process.env.STRIPE_PRICE_ID_SLP_PRO_ANNUAL;
  if (deadline === null || !priceId || !annualOfferOpen()) throw new Error("The annual offer is closed.");

  const price = await stripe.prices.retrieve(priceId);
  if (!correctAnnualPrice(price, priceId)) throw new Error("Sona Pro annual price is unavailable.");
  const coupon = await annualCoupon(stripe, price.product, deadline);
  const now = Date.now();
  if (!annualOfferOpen(now)) throw new Error("The annual offer is closed.");

  return {
    line_items: [{ price: priceId, quantity: 1 }],
    discounts: [{ coupon }],
    custom_text: { submit: { message: terms } },
    expires_at: Math.floor(now / 1000) + CHECKOUT_SECONDS,
  } satisfies Pick<Stripe.Checkout.SessionCreateParams, "line_items" | "discounts" | "custom_text" | "expires_at">;
}
