/** Pure checks shared by the server and the no-network tests. */
export const OFFER_CENTS = 2700;
export const OFFER_SOURCE = "parent-black-friday-v1";
export const accountPattern = /^[a-f0-9]{64}$/;
export const checkoutPattern = /^cs_(?:test|live)_[A-Za-z0-9]+$/;
export const intentPattern = /^pi_[A-Za-z0-9]+$/;
export function mailbox(raw: unknown): string {
  if (typeof raw !== "string") return "";
  const s = raw.trim().toLowerCase();
  return s.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(s) ? s : "";
}
type Price = { id?: string; active?: boolean; type?: string; unit_amount?: number | null; currency?: string };
function matchesPrice(p: Price | null | undefined, id: string): boolean {
  return !!p && p.id === id && p.type === "one_time" && p.unit_amount === OFFER_CENTS && p.currency === "usd";
}
export function canSellPrice(p: Price | null | undefined, id: string): boolean {
  return matchesPrice(p, id) && p?.active === true;
}
type Session = {
  id?: string; mode?: string; payment_status?: string; status?: string | null; livemode?: boolean;
  amount_total?: number | null; currency?: string | null; metadata?: Record<string, string> | null;
  client_reference_id?: string | null; payment_intent?: string | { id?: string } | null;
  line_items?: { data: Array<{ price?: Price | null; quantity?: number | null }>; has_more?: boolean };
};
export function parentOfferPayment(s: Session, bound: string, priceId: string, live: boolean): string | null {
  if (!accountPattern.test(bound) || !s.id || !checkoutPattern.test(s.id) || s.livemode !== live ||
      s.mode !== "payment" || s.status !== "complete" || s.payment_status !== "paid" ||
      s.amount_total !== OFFER_CENTS || s.currency !== "usd" ||
      s.metadata?.source !== OFFER_SOURCE || s.client_reference_id !== bound ||
      s.metadata?.parentAccount !== bound || !s.line_items || s.line_items.has_more ||
      s.line_items.data.length !== 1) return null;
  const [line] = s.line_items.data;
  if (line.quantity !== 1 || !matchesPrice(line.price, priceId)) return null;
  const intent = typeof s.payment_intent === "string" ? s.payment_intent : s.payment_intent?.id;
  return intent && intentPattern.test(intent) ? intent : null;
}
type Intent = {
  id: string; livemode: boolean; status: string; amount_received: number; currency: string;
  latest_charge: string | null | { paid: boolean; captured: boolean; refunded: boolean;
    disputed: boolean; amount_refunded: number; amount: number; currency: string; };
};
export function canUnlockParentPremium(pi: Intent, id: string, live: boolean): boolean {
  const c = pi.latest_charge;
  return pi.id === id && pi.livemode === live && pi.status === "succeeded" &&
    pi.amount_received === OFFER_CENTS && pi.currency === "usd" &&
    !!c && typeof c !== "string" && c.paid === true && c.captured === true &&
    c.refunded === false && c.disputed === false && c.amount_refunded === 0 &&
    c.amount === OFFER_CENTS && c.currency === "usd";
}
export const USE_PARENT_CHALLENGE_LUA = `
local stored = redis.call("GET", KEYS[1])
if not stored then return 0 end
local n = redis.call("INCR", KEYS[2])
if n == 1 then redis.call("EXPIRE", KEYS[2], 600) end
if n > 5 then return 0 end
if stored ~= ARGV[1] then return 0 end
local issued = redis.call("SET", KEYS[3], ARGV[2], "EX", 2592000, "NX")
if not issued or issued.ok ~= "OK" then return 0 end
redis.call("DEL", KEYS[1], KEYS[2])
return 1`;
