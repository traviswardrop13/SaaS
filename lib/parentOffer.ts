import { createHmac, randomBytes, randomInt } from "node:crypto";
import Stripe from "stripe";
import { kvCmd, kvConfigured } from "@/lib/slpAuth";
import { sendParentAccountMail } from "@/lib/mail";
import { accessMailConfig, sendPaidParentAccess } from "@/lib/parentAccessMail";
import { FREE_MODE } from "@/lib/pricing";
import { clientIp, ipBucket } from "@/lib/rateLimit";
import {
  accountPattern, checkoutPattern, intentPattern, mailbox, canSellPrice,
  parentOfferPayment, canUnlockParentPremium, OFFER_SOURCE, USE_PARENT_CHALLENGE_LUA,
} from "@/lib/parentOfferChecks";

export const PARENT_COOKIE = "__Host-sona-parent-premium";
export const PARENT_COOKIE_AGE = 2592000;
const LIVE_ORIGIN = "https://app.speaksona.com";
export function parentOrigin() {
  const candidate = process.env.PARENT_PREMIUM_APP_ORIGIN || LIVE_ORIGIN;
  const parsed = new URL(candidate);
  if (parsed.protocol !== "https:" || parsed.origin !== candidate ||
      (process.env.PARENT_PREMIUM_STRIPE_MODE === "live" && candidate !== LIVE_ORIGIN))
    throw new Unavailable();
  return parsed.origin;
}
const SALE = "sona:parent:premium:v1:" + (process.env.PARENT_PREMIUM_STRIPE_MODE === "live" ? "live:" : "test:");
const PROOF = /^[a-f0-9]{64}$/;
class Unavailable extends Error {}
function need<T>(v: T | undefined): T {
  if (v === undefined) throw new Unavailable();
  return v;
}
function authSecret() {
  const s = (process.env.PARENT_PREMIUM_AUTH_SECRET || "").trim();
  if (s.length < 32 || !kvConfigured()) throw new Unavailable();
  return s;
}
function mac(kind: string, value: string) {
  return createHmac("sha256", authSecret()).update(kind).update("\0").update(value).digest("hex");
}
const token = () => randomBytes(32).toString("hex");
const key = (tok: string) => SALE + "session:" + mac("session", tok);
export function parentConfig() {
  const secret = process.env.PARENT_PREMIUM_STRIPE_KEY || "";
  const mode = process.env.PARENT_PREMIUM_STRIPE_MODE;
  const priceId = process.env.PARENT_PREMIUM_STRIPE_PRICE_ID || "";
  if ((mode !== "live" && mode !== "test") || !new RegExp("^(sk|rk)_" + mode + "_").test(secret) ||
      !/^price_[A-Za-z0-9]+$/.test(priceId)) throw new Unavailable();
  authSecret();
  return { stripe: new Stripe(secret, { maxNetworkRetries: 1, timeout: 7500 }), priceId, live: mode === "live" };
}

const LIMIT = `
local n = redis.call("INCR", KEYS[1])
if n == 1 then redis.call("EXPIRE", KEYS[1], ARGV[1]) end
return n`;
async function limit(k: string, max: number) {
  const n = await kvCmd(["EVAL", LIMIT, 1, SALE + "limit:" + k, 3600]);
  if (typeof n !== "number") throw new Unavailable();
  return n <= max;
}
const ipKey = (req: Request) => mac("ip", ipBucket(clientIp(req)));
function mayEmailParent(address: string, live: boolean) {
  return live || address === mailbox(process.env.PARENT_PREMIUM_TEST_MAILBOX);
}

export async function issueParentChallenge(req: Request, raw: unknown) {
  const { live } = parentConfig();
  const address = mailbox(raw);
  if (!address || !mayEmailParent(address, live)) return { invalid: true } as const;
  const sender = accessMailConfig();
  if (!(await limit("start-ip:" + ipKey(req), 12)) ||
      !(await limit("start-email:" + mac("adult", address), 3))) return { throttled: true } as const;
  const challenge = token();
  const code = String(randomInt(0, 100_000_000)).padStart(8, "0");
  const ck = SALE + "challenge:" + challenge;
  if ((await kvCmd(["SET", ck, mac("code", challenge + "\0" + address + "\0" + code), "EX", 600, "NX"])) !== "OK")
    throw new Unavailable();
  try {
    await sendParentAccountMail({
      to: address, subject: "Your Sona parent sign-in code",
      text: "Your Sona parent sign-in code is " + code + ". It expires in 10 minutes. If you didn’t request this, ignore this email.",
      html: "<p>Your Sona parent sign-in code is <strong>" + code + "</strong>.</p><p>It expires in 10 minutes. If you didn’t request this, ignore this email.</p>",
      idempotencyKey: "sona-parent-" + challenge,
    }, sender);
  } catch {
    await kvCmd(["DEL", ck]);
    throw new Unavailable();
  }
  return { challenge } as const;
}

export async function useParentChallenge(req: Request, raw: unknown, challenge: unknown, code: unknown) {
  const { live } = parentConfig();
  const address = mailbox(raw);
  if (!address || !mayEmailParent(address, live) || typeof challenge !== "string" || !PROOF.test(challenge) ||
      typeof code !== "string" || !/^\d{8}$/.test(code) ||
      !(await limit("verify-ip:" + ipKey(req), 70))) return null;
  const session = token();
  const value = need(await kvCmd(["EVAL", USE_PARENT_CHALLENGE_LUA, 3,
    SALE + "challenge:" + challenge, SALE + "attempts:" + challenge, key(session),
    mac("code", challenge + "\0" + address + "\0" + code),
    JSON.stringify({ account: mac("adult", address), address })]));
  return value === 1 ? session : null;
}
export async function parentAccount(tok: string | undefined): Promise<{ account: string; address: string } | null> {
  if (!tok || !PROOF.test(tok)) return null;
  const stored = need(await kvCmd(["GET", key(tok)]));
  if (typeof stored !== "string") return null;
  const j = JSON.parse(stored) as { account?: string; address?: string };
  const address = mailbox(j.address);
  return address && j.account && accountPattern.test(j.account) && j.account === mac("adult", address)
    ? { account: j.account, address } : null;
}
export async function forgetParentDevice(tok: string | undefined) {
  if (tok && PROOF.test(tok)) need(await kvCmd(["DEL", key(tok)]));
}

export async function parentPremiumStatus(account: string) {
  const data = need(await kvCmd(["SMEMBERS", SALE + "paid:" + account]));
  if (!Array.isArray(data)) throw new Unavailable();
  if (data.length === 0) return false;
  const { stripe, live } = parentConfig();
  let error = false;
  // Check authoritative charge state so refunds/disputes revoke access even
  // if their webhook delivery is missed or arrives out of order.
  for (const id of data) {
    if (typeof id !== "string" || !intentPattern.test(id)) continue;
    try {
      const pi = await stripe.paymentIntents.retrieve(id, { expand: ["latest_charge"] });
      if (canUnlockParentPremium(pi, id, live)) return true;
    } catch { error = true; }
  }
  if (error) throw new Unavailable();
  return false;
}

export function parentSaleOpen(now = Date.now()) {
  const ends = Date.parse(process.env.PARENT_PREMIUM_SALE_END_ISO || "");
  return !FREE_MODE && process.env.PARENT_PREMIUM_SELL === "on" && Number.isFinite(ends) && now < ends - 31 * 60_000;
}
// A checkout attempt is private until its Stripe session and parent binding
// are published together. A late Stripe response cannot revive an abandoned
// attempt after another tab has reserved a replacement.
const RESERVE_CHECKOUT = `-- parent-checkout:reserve
if (redis.call("GET", KEYS[1]) or "") ~= ARGV[1] then return 0 end
redis.call("SET", KEYS[1], ARGV[2], "EX", 86400)
return 1`;
const PUBLISH_CHECKOUT = `-- parent-checkout:publish
local current = redis.call("GET", KEYS[1])
if current ~= ARGV[1] and current ~= ARGV[2] then return 0 end
redis.call("SET", KEYS[2], ARGV[3])
redis.call("SET", KEYS[1], ARGV[2])
return 1`;
const attemptPattern = /^creating:([0-9]+):[a-f0-9]{64}$/;

export async function createParentCheckout(who: { account: string; address: string }, now = Date.now()) {
  if (!parentSaleOpen(now)) return { closed: true } as const;
  if (!parentCheckoutStartUrl(now)) throw new Unavailable();
  const ends = Date.parse(process.env.PARENT_PREMIUM_SALE_END_ISO!);
  const offerPage = parentOrigin() + "/parent-premium.html";
  const { stripe, priceId, live } = parentConfig();
  if (!isWebhookSecretSet() || !mayEmailParent(who.address, live)) throw new Unavailable();
  accessMailConfig();
  if (!canSellPrice(await stripe.prices.retrieve(priceId), priceId)) throw new Unavailable();
  if (await parentPremiumStatus(who.account)) return { already: true } as const;
  const pendingKey = SALE + "pending:" + who.account;
  const pending = need(await kvCmd(["GET", pendingKey]));
  if (pending !== null && typeof pending !== "string") throw new Unavailable();
  let attempt = typeof pending === "string" ? pending : "";
  if (checkoutPattern.test(attempt)) {
    const prior = await stripe.checkout.sessions.retrieve(attempt);
    if (prior.id !== attempt) throw new Unavailable();
    if (prior.status === "open" && prior.url) return { url: prior.url } as const;
    if (prior.status === "complete") return { processing: true } as const;
    if (prior.status !== "expired") throw new Unavailable();
  } else if (attempt && !attemptPattern.test(attempt)) {
    throw new Unavailable();
  }

  const nowSeconds = Math.floor(now / 1000);
  const endSeconds = Math.floor(ends / 1000);
  let deadline = Number(attemptPattern.exec(attempt)?.[1] || 0);
  // Stripe needs 30 minutes for a new session. During a normal retry, send
  // the same key and exact expiry. If the response never reached our store
  // and there is too little time left, reserve a fresh, publishable attempt.
  if (deadline < nowSeconds + 31 * 60 || deadline > endSeconds) {
    deadline = Math.min(endSeconds, nowSeconds + 3600);
    attempt = "creating:" + deadline + ":" + token();
    const reserved = need(await kvCmd(["EVAL", RESERVE_CHECKOUT, 1, pendingKey, pending ?? "", attempt]));
    if (reserved !== 1) return { processing: true } as const;
  }
  const session = await stripe.checkout.sessions.create({
    mode: "payment", customer_email: who.address, payment_method_types: ["card"],
    client_reference_id: who.account, metadata: { source: OFFER_SOURCE, parentAccount: who.account },
    payment_intent_data: { metadata: { source: OFFER_SOURCE, parentAccount: who.account } },
    expires_at: deadline, line_items: [{ price: priceId, quantity: 1 }],
    success_url: offerPage + "?paid=1", cancel_url: offerPage + "?checkout=1&cancelled=1",
  }, { idempotencyKey: "sona-parent-" + attempt });
  if (!session.url || !checkoutPattern.test(session.id)) throw new Unavailable();
  const published = need(await kvCmd(["EVAL", PUBLISH_CHECKOUT, 2, pendingKey, SALE + "checkout:" + session.id,
    attempt, session.id, who.account]));
  if (published !== 1) return { processing: true } as const;
  return { url: session.url } as const;
}
const isWebhookSecretSet = () => (process.env.PARENT_PREMIUM_STRIPE_WEBHOOK_SECRET || "").startsWith("whsec_");

export function parentCheckoutStartUrl(now = Date.now()): string | null {
  // Explicit origin required even though parentOrigin() has a fallback for
  // recovery sessions. Directory rendering makes no Stripe or mail calls.
  if (!parentSaleOpen(now) || !process.env.PARENT_PREMIUM_APP_ORIGIN) return null;
  try {
    const origin = parentOrigin();
    const { live } = parentConfig();
    if (!live && !mailbox(process.env.PARENT_PREMIUM_TEST_MAILBOX)) return null;
    if (!isWebhookSecretSet()) return null;
    accessMailConfig();
    return origin + "/parent-premium.html?checkout=1";
  } catch { return null; }
}

export async function parentWebhook(raw: string, signature: string): Promise<"ok" | "invalid"> {
  const { stripe, priceId, live } = parentConfig();
  if (!isWebhookSecretSet()) throw new Unavailable();
  let event: Stripe.Event;
  try { event = stripe.webhooks.constructEvent(raw, signature, process.env.PARENT_PREMIUM_STRIPE_WEBHOOK_SECRET!); }
  catch { return "invalid"; }
  if (event.livemode !== live || event.type !== "checkout.session.completed") return "ok";
  const object = event.data.object;
  if (object.metadata?.source !== OFFER_SOURCE) return "ok";
  if (!checkoutPattern.test(object.id)) return "invalid";
  const bound = need(await kvCmd(["GET", SALE + "checkout:" + object.id]));
  if (typeof bound !== "string" || !accountPattern.test(bound)) throw new Unavailable();
  const session = await stripe.checkout.sessions.retrieve(object.id, { expand: ["line_items"] });
  if (session.id !== object.id) return "invalid";
  const paymentId = parentOfferPayment(session, bound, priceId, live);
  if (!paymentId) return "ok";
  const pi = await stripe.paymentIntents.retrieve(paymentId, { expand: ["latest_charge"] });
  if (!canUnlockParentPremium(pi, paymentId, live)) return "ok";
  const saved = await kvCmd(["SADD", SALE + "paid:" + bound, paymentId]);
  if (saved !== 0 && saved !== 1) throw new Unavailable();

  // The server supplied customer_email when it created this Checkout. The
  // paid grant is already durable. A bad recipient must never be emailed;
  // keep the paid grant and let a non-2xx status flag the mismatch for review.
  const address = mailbox(session.customer_email) || mailbox(session.customer_details?.email);
  if (!address || !mayEmailParent(address, live) || mac("adult", address) !== bound) throw new Unavailable();
  await sendPaidParentAccess(kvCmd, SALE, paymentId, address, accessMailConfig());
  return "ok";
}
