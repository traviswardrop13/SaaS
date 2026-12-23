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
 * test-mode payment link is recognized: the buyer is always the session's customer email.
 * A creator reference, if present, is never evidence of ownership.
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

/** The address the buyer typed at Checkout. An optional creator reference never identifies a buyer. */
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
/** A full refund of this payment. Kept so a later delivery of the checkout cannot grant it again. */
export const parentLifeRefundedKey = (ref: string) => "parentlife:refunded:" + ref;
const REFUND_KEEP_SEC = 2 * 365 * 86400;

export function grantRefs(raw: unknown): string[] {
  if (typeof raw !== "string" || !raw) return [];
  try {
    const j = JSON.parse(raw) as { kind?: unknown; refs?: unknown; ref?: unknown };
    if (j.kind !== PARENT_LIFETIME_PLAN) return [];
    const list = typeof j.refs === "string" ? j.refs.split(",") : (typeof j.ref === "string" ? [j.ref] : []);
    return list.map((s) => s.trim()).filter(Boolean);
  } catch {
    return [];
  }
}

export function isLifetimeGrant(raw: unknown): boolean {
  return grantRefs(raw).length > 0;
}

/** Stripe search quotes a string in single quotes. Escape a quote or backslash so an address cannot change the query. */
export function stripeSearchQuote(value: string): string {
  return value.replace(/\\/g, "\\\\").replace(/'/g, "\\'");
}

/**
 * A payment-link buyer recorded as a Stripe customer, not as a subscription.
 * The $27 link often creates no customer (`customer_creation: if_required`)
 * and never a subscription. When the webhook's `parentlife:` grant is missing
 * — the purchase arrived before that recorder shipped, or the event was
 * answered before this price was known — Restore still has the customer
 * someone recorded: metadata `access` lifetime, matched to the address the
 * parent types (the customer's own email, or `paid_by` when that customer is
 * the child's account).
 */
export function customerLifetime(customer: unknown, email: string): boolean {
  const c = obj(customer);
  if (c.deleted === true) return false;
  const md = obj(c.metadata);
  if (String(md.access || "").trim().toLowerCase() !== "lifetime") return false;
  const want = cleanEmail(email);
  if (!want) return false;
  return cleanEmail(c.email) === want || cleanEmail(md.paid_by) === want;
}

/** The payment the customer metadata names, when it is a payment intent. */
export function lifetimePaymentRefFromCustomer(customer: unknown): string {
  const pi = obj(obj(customer).metadata).paid_payment_intent;
  return typeof pi === "string" && pi.startsWith("pi_") ? pi : "";
}

type LifetimeSearch = {
  customers: {
    search?: (args: { query: string; limit: number }) => Promise<{ data?: unknown[] }>;
  };
};

/**
 * `yes` when one of these customers paid for lifetime access and that payment
 * is not refunded. `refunded` when the only matches were refunded, so a
 * complimentary subscription on the same customer must not put the access
 * back. `no` when nothing matched. `unknown` when the payer search or the
 * refund mark did not answer: that is not "never paid". `listed` is
 * customers.list for the typed address. Search runs only when that list has
 * no lifetime customer, for `paid_by`. `refunded` is the app's own refund
 * mark (parentlife:refunded:<payment>): yes, no, or unknown.
 */
export async function paymentLinkLifetime(
  stripe: LifetimeSearch,
  email: string,
  listed: unknown[],
  refunded: (ref: string) => Promise<"yes" | "no" | "unknown">,
): Promise<"yes" | "refunded" | "no" | "unknown"> {
  const want = cleanEmail(email);
  if (!want) return "no";
  const seen = new Map<string, unknown>();
  const add = (c: unknown) => {
    const id = idOf(c) || cleanEmail(obj(c).email);
    if (id && !seen.has(id)) seen.set(id, c);
  };
  for (const c of listed) if (customerLifetime(c, want)) add(c);
  if (seen.size === 0 && typeof stripe.customers.search === "function") {
    const query = "metadata['access']:'lifetime' AND metadata['paid_by']:'" + stripeSearchQuote(want) + "'";
    try {
      const found = await stripe.customers.search({ query, limit: 10 });
      for (const c of found.data || []) if (customerLifetime(c, want)) add(c);
    } catch {
      // The list did not see this address. A failed search is not "nobody paid".
      return "unknown";
    }
  }
  let blocked = false;
  let unread = false;
  for (const c of seen.values()) {
    const ref = lifetimePaymentRefFromCustomer(c);
    if (!ref) return "yes";
    const state = await refunded(ref);
    if (state === "unknown") { unread = true; continue; }
    if (state === "yes") { blocked = true; continue; }
    return "yes";
  }
  if (unread) return "unknown";
  return blocked ? "refunded" : "no";
}

export type GrantKv = (cmd: (string | number)[]) => Promise<unknown>;
export type GrantSave = "saved" | "refunded" | "failed";
export type GrantDrop = "noted" | "revoked" | "kept" | "failed";

/**
 * Add this payment to the buyer's lifetime access, unless it was already
 * refunded (including a refund that arrived before the checkout event).
 * One script, so the refund mark and the grant cannot pass each other.
 * `refs` lists every payment still paid; refunding one leaves the others.
 */
const ADD_GRANT = `-- parentlife:add
if redis.call("EXISTS", KEYS[1]) == 1 then return "refunded" end
local raw = redis.call("GET", KEYS[2])
local refs = ARGV[1]
if raw then
  local old = string.match(raw, '"refs":"([^"]*)"')
  if not old then old = string.match(raw, '"ref":"([^"]*)"') or "" end
  if old ~= "" then
    if not string.find("," .. old .. ",", "," .. ARGV[1] .. ",", 1, true) then refs = old .. "," .. ARGV[1] else refs = old end
  end
end
local last = refs
local comma = string.match(refs, "^.*,([^,]+)$")
if comma then last = comma end
local rec = '{"kind":"parent-lifetime","email":"' .. ARGV[2] .. '","ref":"' .. last .. '","refs":"' .. refs .. '","session":"' .. ARGV[4] .. '","at":"' .. ARGV[3] .. '"}'
redis.call("SET", KEYS[2], rec)
redis.call("SET", KEYS[3], ARGV[2])
return "saved"`;

/**
 * Record the refund first, then take only this payment off the grant.
 * The payment index is removed in the same script, so a failed run leaves
 * both the grant and the way back to its buyer.
 */
const DROP_GRANT = `-- parentlife:drop
redis.call("SET", KEYS[1], "1", "EX", ARGV[2])
local email = redis.call("GET", KEYS[2])
if not email then return "noted" end
local grant = "parentlife:" .. email
local raw = redis.call("GET", grant)
local old = ""
if raw then
  old = string.match(raw, '"refs":"([^"]*)"')
  if not old then old = string.match(raw, '"ref":"([^"]*)"') or "" end
end
local kept = {}
for part in string.gmatch(old, "[^,]+") do
  if part ~= ARGV[1] then table.insert(kept, part) end
end
if #kept == 0 then
  redis.call("DEL", grant)
else
  local list = table.concat(kept, ",")
  local last = kept[#kept]
  local session = string.match(raw, '"session":"([^"]*)"') or ""
  local at = string.match(raw, '"at":"([^"]*)"') or ""
  redis.call("SET", grant, '{"kind":"parent-lifetime","email":"' .. email .. '","ref":"' .. last .. '","refs":"' .. list .. '","session":"' .. session .. '","at":"' .. at .. '"}')
end
redis.call("DEL", KEYS[2])
if #kept == 0 then return "revoked" end
return "kept"`;

/** Remember that this address paid for parent lifetime access. Safe to repeat. */
export async function saveParentGrant(
  kv: GrantKv, email: string, ref: string, sessionId: string,
): Promise<GrantSave> {
  const who = cleanEmail(email);
  if (!who || !ref) return "failed";
  const answer = await kv([
    "EVAL", ADD_GRANT, 3,
    parentLifeRefundedKey(ref), parentLifeKey(who), parentLifeRefKey(ref),
    ref, who, new Date().toISOString(), sessionId,
  ]);
  if (answer === "saved" || answer === "refunded") return answer;
  return "failed";
}

/** Take one payment back. A refund that arrives before the checkout is remembered. */
export async function dropParentGrant(kv: GrantKv, ref: string): Promise<GrantDrop> {
  if (!ref) return "failed";
  const answer = await kv([
    "EVAL", DROP_GRANT, 2,
    parentLifeRefundedKey(ref), parentLifeRefKey(ref),
    ref, REFUND_KEEP_SEC,
  ]);
  if (answer === "noted" || answer === "revoked" || answer === "kept") return answer;
  return "failed";
}
