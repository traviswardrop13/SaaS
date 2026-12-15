import { randomBytes } from "node:crypto";
import { NextRequest, NextResponse } from "next/server";
import { FREE_MODE, WEB_SALES } from "@/lib/pricing";
import { clinicianRole, kvCmd, replaceSlpAccount } from "@/lib/slpAuth";
import { slpAppRequest } from "@/lib/slpApp";
import { cleanEmail, lifetimeIds } from "@/lib/stripePurchase";
import { CARE_COOKIE, VISITOR_COOKIE, denyKey, visitorPattern } from "@/lib/partnerGuard";

// Deliberately independent of the peer program and its existing Stripe coupon.
export const partnersOn = () => process.env.SONA_PARTNERS === "1";

// 40% of each collected payment, including renewals. One source of truth
// for dashboard, checkout records and commission math.
export const PARTNER_BPS = 4000;

// Keep a subscription's configured identity for its renewals even after new
// family web sales close. The public entry point below alone opens sales.
export function subscriptionOffer() {
  const live = process.env.VERCEL_ENV === "production";
  const id = process.env.SONA_PARENT_SUB_LINK_ID || "";
  const url = process.env.SONA_PARENT_SUB_LINK_URL || "";
  const recurring = process.env.SONA_PARENT_SUB_INTERVAL;
  const priceCents = Number(process.env.SONA_PARENT_SUB_CENTS);
  if (!/^plink_[a-zA-Z0-9]+$/.test(id) || lifetimeIds().has(id) ||
      !/^https:\/\/buy\.stripe\.com\/(test_)?[a-zA-Z0-9]+$/.test(url) ||
      url.includes("/test_") === live || !Number.isSafeInteger(priceCents) || priceCents < 1 ||
      (recurring !== "month" && recurring !== "year")) return null;
  return { id, url, priceCents, live, recurring: recurring as "month" | "year", bps: PARTNER_BPS };
}

// The separate, already-sold lifetime payment link in lib/stripePurchase.
// Never reopen the retired website subscription checkout. A preview can
// only use an explicitly configured Stripe TEST link and isolated test data.
export function partnerOffer() {
  if (!partnersOn() || FREE_MODE || !(process.env.SONA_PARTNER_SECRET || process.env.SLP_AUTH_SECRET)) return null;
  const bps = PARTNER_BPS;
  if (process.env.SONA_PARENT_SUB_LINK_ID) return WEB_SALES ? subscriptionOffer() : null;
  const live = process.env.VERCEL_ENV === "production";
  const id = live ? "plink_1UlFeaEg0RAWkp6ZTdItxVnH" : process.env.SONA_PARTNER_TEST_LINK_ID || "";
  const url = live ? "https://buy.stripe.com/5kQcN5f8P0b9bi57Jiebu01" : process.env.SONA_PARTNER_TEST_LINK_URL || "";
  if (!lifetimeIds().has(id) || !id.startsWith("plink_") ||
      (!live && !/^https:\/\/buy\.stripe\.com\/test_[a-zA-Z0-9]+$/.test(url))) return null;
  return { id, url, bps, live, priceCents: 2700, recurring: undefined };
}

export const publicCode = /^[0-9a-f]{24}$/;
export const reference = /^sp_[0-9a-f]{32}$/;
export const ownerKey = (code: string) => "partner:owner:" + code;
export const ticketKey = (ref: string) => "partner:ticket:" + ref;
export const noCache = (body: object, status = 200) => NextResponse.json(body, { status, headers: {
  "Cache-Control": "private, no-store", "Referrer-Policy": "no-referrer",
} });
export const unavailable = () => noCache({ ok: false, error: "We couldn’t check right now. Please try again." }, 503);

export async function read(...cmd: (string | number)[]) {
  const value = await kvCmd(cmd);
  if (value === undefined) throw new Error("partner store unavailable");
  return value;
}

export function webOnly(req: NextRequest) {
  const ua = req.headers.get("user-agent");
  return !slpAppRequest(ua) && !/\bSona(?:Family)?App\//i.test(ua || "");
}

export async function visitorAllowed(req: NextRequest) {
  if (!webOnly(req) || req.cookies.has("slp_session") || req.cookies.has(CARE_COOKIE)) return false;
  const visitor = req.cookies.get(VISITOR_COOKIE)?.value;
  return !visitor || (visitorPattern.test(visitor) && (await read("GET", denyKey(visitor))) === null);
}

export function eligibleAccount(account: Record<string, unknown>) {
  // Pre-role accounts explicitly attest to being an SLP or SLPA at enrollment.
  return !!account && (!account.clinicianRole || !!clinicianRole(account.clinicianRole));
}

// Check both directions on every use. Recreating an account at the same
// address must not inherit a creator link or earlier commissions.
export async function creator(code: string) {
  if (!publicCode.test(code)) return "";
  const email = cleanEmail(await read("GET", ownerKey(code)));
  if (!email) return "";
  const raw = await read("GET", "slpacct:" + email);
  if (typeof raw !== "string") return "";
  const account = JSON.parse(raw);
  return eligibleAccount(account) && account.partnerCode === code && account.partnerAcceptedAt ? email : "";
}

export async function myCode(email: string, enroll: boolean) {
  const key = "slpacct:" + email;
  for (let attempt = 0; attempt < 3; attempt++) {
    const raw = await read("GET", key);
    if (typeof raw !== "string") return null;
    const account = JSON.parse(raw);
    if (!eligibleAccount(account)) return null;
    if (account.partnerCode) {
      if (await creator(account.partnerCode) !== email) throw new Error("unverified link");
      return account.partnerCode as string;
    }
    if (!enroll) return "";
    const code = randomBytes(12).toString("hex");
    if (await read("SET", ownerKey(code), email, "NX") !== "OK") continue;
    const saved = await replaceSlpAccount(key, raw, { ...account, partnerCode: code, partnerAcceptedAt: Date.now() });
    if (saved === "OK") return code;
    // The store may have saved a write whose reply was lost. Re-read it.
    const current = await read("GET", key);
    if (typeof current === "string" && JSON.parse(current).partnerCode === code) return code;
    await read("DEL", ownerKey(code));
  }
  throw new Error("profile changed during enrollment");
}
