import { BF_COUPON, BF_OFFER, PRO_PLAN } from "@/lib/caseload";

/**
 * A STRIPE PAYMENT THAT SHOULD BECOME A SONA LOGIN (10 Dec 2026).
 *
 * Parents buy the $27 lifetime access from a Stripe payment link, not from
 * the app and not from /api/checkout. SLPs buy Sona Pro from /plans, the
 * dashboard, or a payment link. This file only decides what a Checkout
 * Session or a charge IS. The webhook writes the grant and sends the email.
 *
 * The live parent link (one-time, $27):
 *   plink_1UlFeaEg0RAWkp6ZTdItxVnH
 *   https://buy.stripe.com/5kQcN5f8P0b9bi57Jiebu01
 *   product prod_ViHc2rxApucCcP
 *   price   price_1Ugr3MEg0RAWkp6ZqwJq9gQt
 *
 * STRIPE_LIFETIME_IDS replaces that list when set (comma-separated prod_,
 * price_, or plink_ ids) so a test-mode link can be added without a deploy.
 * An empty value turns the list off. Metadata plan `parent-lifetime` on the
 * Checkout Session matches even when the list doesn't, which is how a
 * test-mode payment link is recognized: payment links cannot set
 * client_reference_id, and the buyer is the session's customer email.
 *
 * A paid subscription session is never lifetime. Listing Checkout Sessions
 * from /api/subscription is the old hole (a cancelled subscriber restored
 * permanent access). The webhook records one grant per payment; restore
 * reads that grant.
 */

export const PARENT_LIFETIME_PLAN = "parent-lifetime";

/** The live $27 payment link, its product and its price. Not a secret. */
export const LIFETIME_IDS_DEFAULT =
  "prod_ViHc2rxApucCcP,price_1Ugr3MEg0RAWkp6ZqwJq9gQt,plink_1UlFeaEg0RAWkp6ZTdItxVnH";

const ID_RE = /^(prod|price|plink)_[A-Za-z0-9]+$/;
const EMAIL_RE = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;

export function lifetimeIds(raw: string | undefined = process.env.STRIPE_LIFETIME_IDS): Set<string> {
  const src = raw == null ? LIFETIME_IDS_DEFAULT : raw;
  return new Set(src.split(",").map((s) => s.trim()).filter((s) => ID_RE.test(s)));
}

export function cleanEmail(v: unknown): string {
  const s = typeof v === "string" ? v.trim().toLowerCase() : "";
  return s.length <= 254 && EMAIL_RE.test(s) ? s : "";
}

type Obj = Record<string, unknown>;
const obj = (v: unknown): Obj => (v && typeof v === "object" && !Array.isArray(v) ? (v as Obj) : {});

function idOf(v: unknown): string {
  if (typeof v === "string") return v;
  const id = obj(v).id;
  return typeof id === "string" ? id : "";
}

/** The address the buyer typed at Checkout. Payment links cannot set client_reference_id, so that field is never read. */
export function sessionBuyerEmail(session: unknown): string {
  const s = obj(session);
  return cleanEmail(obj(s.customer_details).email) || cleanEmail(s.customer_email) || cleanEmail(obj(s.customer).email);
}

/** Payment intent when Stripe sent one, otherwise the Checkout Session id. */
export function paymentRef(session: unknown): string {
  const s = obj(session);
  const pi = idOf(s.payment_intent);
  if (pi.startsWith("pi_")) return pi;
  const sid = s.id;
  return typeof sid === "string" ? sid : "";
}

export type LifetimeRead =
  | { kind: "no" }
  | { kind: "lines"; sessionId: string }
  | { kind: "yes"; email: string; ref: string; sessionId: string };

function linesMatch(session: Obj, ids: Set<string>): boolean | null {
  const data = obj(session.line_items).data;
  if (!Array.isArray(data)) return null;
  return data.some((it) => {
    const price = obj(obj(it).price);
    const product = idOf(price.product);
    return ids.has(idOf(price.id)) || (!!product && ids.has(product));
  });
}

/**
 * A paid one-time Checkout Session that is the parent lifetime purchase.
 * `lines` means the price and product are not on the event (Checkout does
 * not include line items) and the configured list can only be checked by
 * asking Stripe. A match with an empty email still needs the Customer.
 */
export function readLifetime(session: unknown, ids: Set<string> = lifetimeIds()): LifetimeRead {
  const s = obj(session);
  if (s.mode !== "payment" || s.payment_status !== "paid") return { kind: "no" };
  const sessionId = typeof s.id === "string" ? s.id : "";
  const md = obj(s.metadata);
  const link = idOf(s.payment_link);
  let matched = md.plan === PARENT_LIFETIME_PLAN || (!!link && ids.has(link));
  const fromLines = linesMatch(s, ids);
  if (!matched && fromLines === true) matched = true;
  const listHasPrice = [...ids].some((id) => id.startsWith("price_") || id.startsWith("prod_"));
  if (!matched && fromLines === null && sessionId && listHasPrice) return { kind: "lines", sessionId };
  if (!matched) return { kind: "no" };
  const ref = paymentRef(s);
  if (!ref) return { kind: "no" };
  return { kind: "yes", email: sessionBuyerEmail(s), ref, sessionId };
}

export type ProCheckout = {
  email: string;
  sub: string;
  /** The subscription does not yet carry the buyer's address. */
  stamp: boolean;
  /** A clinician who was already signed in on the dashboard. No email. */
  dashboard: boolean;
};

function couponOf(v: unknown): string {
  if (typeof v === "string") return v;
  const o = obj(v);
  if (typeof o.coupon === "string") return o.coupon;
  const nested = idOf(o.coupon);
  if (nested) return nested;
  return o.object === "coupon" && typeof o.id === "string" ? o.id : "";
}

/** The coupon id on a Checkout Session or Subscription, in the shapes Stripe sends. */
export function promoCoupon(carrier: unknown): string {
  const o = obj(carrier);
  const one = couponOf(o.discount);
  if (one) return one;
  const raw = o.discounts;
  const list = Array.isArray(raw) ? raw : (Array.isArray(obj(raw).data) ? (obj(raw).data as unknown[]) : []);
  for (const item of list) {
    const id = couponOf(item);
    if (id) return id;
  }
  return "";
}

/**
 * A Sona Pro bought from a public page (the /discount weekend promo, or
 * /plans), not from a clinician who was already signed in. The coupon
 * `sona-pro-bf-2026` and metadata.offer `bf-2026` are that promo. `from:
 * discount` is the same door if the page says so itself.
 */
export function isPromoPro(meta: unknown, carrier: unknown = meta): boolean {
  const md = obj(meta);
  const from = typeof md.from === "string" ? md.from : "";
  const source = typeof md.source === "string" ? md.source : "";
  if (from === "discount" || source === "discount" || from === "promo" || source === "promo") return true;
  if (md.offer === BF_OFFER) return true;
  return promoCoupon(carrier) === BF_COUPON || promoCoupon(md) === BF_COUPON;
}

/**
 * A completed Sona Pro subscription Checkout. Dashboard checkouts already
 * have an account (metadata.slp set, no payment link, not /plans, not the
 * promo, not GoHighLevel). Payment links, /plans and /discount do not.
 */
export function readProCheckout(session: unknown): ProCheckout | null {
  const s = obj(session);
  if (s.mode !== "subscription") return null;
  if (typeof s.status === "string" && s.status !== "complete") return null;
  const md = obj(s.metadata);
  if (md.plan !== PRO_PLAN) return null;
  const stamped = cleanEmail(md.slp);
  const from = typeof md.from === "string" ? md.from : "";
  const source = typeof md.source === "string" ? md.source : "";
  const link = idOf(s.payment_link);
  return {
    email: sessionBuyerEmail(s) || stamped,
    sub: idOf(s.subscription),
    stamp: !stamped,
    dashboard: !!stamped && !link && !isPromoPro(md, s) && from !== "plans" && source !== "plans" && source !== "ghl",
  };
}

/** The payment intent of a charge Stripe says is fully refunded, or "". */
export function refundedPayment(charge: unknown): string {
  const c = obj(charge);
  if (c.refunded !== true) return "";
  const pi = idOf(c.payment_intent);
  return pi.startsWith("pi_") ? pi : "";
}

export const parentLifeKey = (email: string) => "parentlife:" + cleanEmail(email);
export const parentLifeRefKey = (ref: string) => "parentlife:ref:" + ref;

export function isLifetimeGrant(raw: unknown): boolean {
  if (typeof raw !== "string" || !raw) return false;
  try {
    const j = JSON.parse(raw) as { kind?: unknown };
    return j.kind === PARENT_LIFETIME_PLAN;
  } catch {
    return false;
  }
}

export type GrantKv = (cmd: (string | number)[]) => Promise<unknown>;

/** Remember that this address paid for parent lifetime access. Safe to repeat. */
export async function saveParentGrant(
  kv: GrantKv, email: string, ref: string, sessionId: string,
): Promise<boolean> {
  const who = cleanEmail(email);
  if (!who || !ref) return false;
  const rec = JSON.stringify({
    kind: PARENT_LIFETIME_PLAN, email: who, ref, session: sessionId, at: new Date().toISOString(),
  });
  const saved = await kv(["SET", parentLifeKey(who), rec]);
  const indexed = await kv(["SET", parentLifeRefKey(ref), who]);
  return saved === "OK" && indexed === "OK";
}
