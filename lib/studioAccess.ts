import {
  AppStoreServerAPIClient, Environment, SignedDataVerifier, Status, Type,
  VerificationException, VerificationStatus, type JWSTransactionDecodedPayload,
} from "@apple/app-store-server-library";
import Stripe from "stripe";
import { createPrivateKey } from "node:crypto";
import { FREE_MODE } from "@/lib/pricing";
import { kvConfigured } from "@/lib/slpAuth";
import { isPlanFor, readPlan } from "@/lib/caseload";

// The dashboard remains responsible for the signed-in account, its ordinary
// plan, and the selected family. This is the extra permission to CREATE. A
// family needs neither Studio subscription to play something shared with it.
export async function clinicianStudioAccess(email: string): Promise<boolean> {
  const account = email.trim().toLowerCase();
  if (process.env.SONA_STUDIO_ENABLED !== "1" || !account) return false;
  const grants = (process.env.SONA_STUDIO_CLINICIANS || "").split(",").map(s => s.trim().toLowerCase());
  if (grants.includes(account)) return true;

  // A separate monthly item on this account's Pro subscription. No automatic
  // upsell, new invoice, new customer or change to the existing dashboard gate.
  const price = process.env.STRIPE_PRICE_ID_SLP_STUDIO;
  const key = process.env.STRIPE_SECRET_KEY;
  if (!price || !key || price === process.env.STRIPE_PRICE_ID_SLP_PRO) return false;
  const record = await readPlan(account, undefined, "pro");
  if (!record?.sub) return false;
  const stripe = new Stripe(key, { maxNetworkRetries: 0, timeout: 5000 });
  const sub = await stripe.subscriptions.retrieve(record.sub);
  if (sub.id !== record.sub || !isPlanFor(sub, account, "pro") ||
      !["active", "trialing"].includes(sub.status) || sub.pause_collection) return false;
  return sub.items.data.some(item => item.price.id === price && item.price.recurring?.interval === "month" &&
    item.price.recurring.interval_count === 1 && (item.quantity ?? 1) > 0 && item.current_period_end > Date.now() / 1000);
}

const APP_ID = 6785755867;
const BUNDLE = "com.speaksona.app";
const PRODUCT = "com.speaksona.app.studio.monthly";
// Upgrade in the existing subscription group so a family cannot subscribe
// to monthly Premium and monthly Studio at the same time.
const GROUP = "22245134";

function apple() {
  const roots = process.env.SONA_STUDIO_APPLE_ROOTS;
  const issuer = process.env.SONA_STUDIO_APPLE_ISSUER_ID;
  const keyId = process.env.SONA_STUDIO_APPLE_KEY_ID;
  const privateKey = process.env.SONA_STUDIO_APPLE_PRIVATE_KEY;
  if (!roots || !issuer || !keyId || !privateKey) throw Error("Studio verification unavailable");
  // Never let a request choose the environment or supply a trust anchor.
  const sandbox = process.env.SONA_STUDIO_APPLE_SANDBOX === "1";
  if (sandbox && (process.env.VERCEL_ENV === "production" ||
      (!process.env.VERCEL_ENV && process.env.NODE_ENV === "production"))) throw Error("Studio verification unavailable");
  const environment = sandbox ? Environment.SANDBOX : Environment.PRODUCTION;
  const certificates = roots.split(",").map(s => Buffer.from(s.trim(), "base64"));
  const verifier = new SignedDataVerifier(certificates, true, environment, BUNDLE, APP_ID);
  const key = privateKey.replace(/\\n/g, "\n");
  if (createPrivateKey(key).asymmetricKeyDetails?.namedCurve !== "prime256v1") throw Error("Studio verification unavailable");
  const client = new AppStoreServerAPIClient(key, keyId, issuer, BUNDLE, environment);
  return { environment, verifier, client };
}

// For NEW offers only. Existing purchases and restores can still use guided
// activities during a model outage. A missing model must never sell a new plan.
export function parentStudioProduct(): string | null {
  // Independent of the Swift build and the writer. Pausing NEW offers must
  // leave receipt verification, paid creation and family playback intact.
  if (process.env.SONA_STUDIO_PARENT_SALES !== "1") return null;
  const budgets = [Number(process.env.SONA_STUDIO_HOURLY ?? 12),Number(process.env.SONA_STUDIO_DAILY ?? 250)];
  if (!budgets.every(n => Number.isSafeInteger(n) && n > 0) ||
      process.env.SONA_STUDIO_ENABLED !== "1" || FREE_MODE || !kvConfigured() ||
      !process.env.SLP_AUTH_SECRET?.trim() || !process.env.ANTHROPIC_API_KEY?.trim() ||
      !process.env.SONA_STUDIO_MODEL?.trim()) return null;
  try {
    apple();
    return PRODUCT;
  } catch { return null; }
}

type LiveTransaction = JWSTransactionDecodedPayload & { transactionId:string, originalTransactionId:string };
function valid(tx: JWSTransactionDecodedPayload, environment: Environment): tx is LiveTransaction {
  const now = Date.now();
  return tx.bundleId === BUNDLE && tx.environment === environment && tx.productId === PRODUCT &&
    tx.type === Type.AUTO_RENEWABLE_SUBSCRIPTION && tx.subscriptionGroupIdentifier === GROUP &&
    typeof tx.transactionId === "string" && /^[0-9]{1,32}$/.test(tx.transactionId) &&
    typeof tx.originalTransactionId === "string" && /^[0-9]{1,32}$/.test(tx.originalTransactionId) &&
    tx.revocationDate == null && tx.revocationReason == null && tx.revocationType == null && !tx.isUpgraded &&
    typeof tx.purchaseDate === "number" && tx.purchaseDate > 0 && tx.purchaseDate <= now &&
    typeof tx.expiresDate === "number" && tx.expiresDate > now;
}

// A signed transaction may predate a refund or an upgrade. Check the latest
// subscription directly with Apple every time. Neither proof is a substitute
// for the other. Never log the JWS, return the transaction number to the app,
// or use an email or RevenueCat marketing attribute as proof of ownership.
export async function parentStudioActor(jws: unknown): Promise<string | null> {
  if (process.env.SONA_STUDIO_ENABLED !== "1" || typeof jws !== "string" ||
      jws.length > 24000 || !/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]{86}$/.test(jws)) return null;
  const { environment, verifier, client } = apple();
  try {
    const device = await verifier.verifyAndDecodeTransaction(jws);
    if (!valid(device, environment)) return null;
    const state = await client.getAllSubscriptionStatuses(device.originalTransactionId, [Status.ACTIVE]);
    if (state.bundleId !== BUNDLE || state.environment !== environment ||
        (environment === Environment.PRODUCTION && state.appAppleId !== APP_ID)) return null;
    const group = state.data?.find(g => g.subscriptionGroupIdentifier === GROUP);
    const latest = group?.lastTransactions?.find(t => t.originalTransactionId === device.originalTransactionId);
    if (latest?.status !== Status.ACTIVE || !latest.signedTransactionInfo) return null;
    const current = await verifier.verifyAndDecodeTransaction(latest.signedTransactionInfo);
    if (!valid(current, environment) || current.transactionId !== device.transactionId ||
        current.originalTransactionId !== device.originalTransactionId) return null;
    return current.originalTransactionId;
  } catch (error) {
    if (error instanceof VerificationException && error.status !== VerificationStatus.RETRYABLE_VERIFICATION_FAILURE) return null;
    throw Error("Studio verification unavailable");
  }
}
