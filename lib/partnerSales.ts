import { createHmac } from "node:crypto";
import { mailbox } from "@/lib/report";
import { cleanEmail, parentLifeRefundedKey } from "@/lib/stripePurchase";
import { denyKey, visitorPattern } from "@/lib/partnerGuard";
import { partnersOn, creator, PARTNER_BPS, read, reference, ticketKey } from "@/lib/partners";

type Plan = "once" | "month" | "year";
type Ticket = { code: string; visitor: string; plan: Plan; created: number; live: boolean; bps: number };
type Payment = {
  // gross is commissionable pre-tax revenue. charged includes the tax
  // collected and uses the same units as Stripe's cumulative refund.
  ref: string; buyer: string; reference: string; live: boolean; gross: number; charged: number;
  plan: Plan; subscription?: string; created: number;
};
type Sale = {
  ref: string; code: string; visitor: string; adult: string; live: boolean; gross: number; charged?: number; plan: Plan;
  bps: number; at: number; approved?: number; paid?: number; approvedAt?: number;
  paidAt?: number; rejectedAt?: number; recoveredAt?: number; recoveredCents?: number;
};
const saleKey = (ref: string) => "partner:sale:" + ref;
const refundKey = (ref: string) => "partner:refund:" + ref;
const clientKey = (adult: string) => "partner:client:" + adult;
const index = (live: boolean, code = "all") => "partner:index:" + (live ? "live:" : "test:") + code;
const validRef = /^pi_[a-zA-Z0-9_]{1,120}$/;
const isLive = () => process.env.VERCEL_ENV === "production";

// Only the actual checkout adult. No roster, invite address, child id, or
// clinician code enters this ledger. Check known join-page opt-ins even on
// a different browser, and repeat that check before approving AND settling.
function adultKey(email: string) {
  const secret = process.env.SONA_PARTNER_SECRET || process.env.SLP_AUTH_SECRET;
  if (!secret) throw new Error("missing partner secret");
  return createHmac("sha256", secret).update("affiliate-adult:" + mailbox(email)).digest("hex");
}

async function knownClient(adult: string) {
  if (await read("GET", clientKey(adult)) !== null) return true;
  // Existing ledger is capped at 10,000. Keep only a deny marker on a match.
  for (let i = 0; i < 10000; i += 250) {
    const rows = await read("LRANGE", "leads:all", i, i + 249);
    if (!Array.isArray(rows)) throw new Error("unable to check existing joins");
    for (const row of rows) {
      const entry = JSON.parse(row);
      if (entry.source === "join" && entry.email && adultKey(entry.email) === adult) {
        await read("SET", clientKey(adult), "1");
        return true;
      }
    }
    if (rows.length < 250) break;
  }
  return false;
}

// Claim exactly one purchase or subscription per random reference. For a
// renewal the original server-issued ticket is part of the immutable claim,
// even after the public checkout link expires. Never trust a creator code
// passed directly to Stripe. Only the verified webhook calls this function.
export async function recordPayment(input: Payment): Promise<void> {
  if (input.live !== isLive() || !reference.test(input.reference) || !validRef.test(input.ref) ||
      !Number.isSafeInteger(input.charged) || input.charged < input.gross ||
      !Number.isSafeInteger(input.gross) || input.gross < 1 || input.gross > 1e7) return;
  const binding = input.plan === "once" ? input.ref : input.subscription || "";
  if (input.plan !== "once" && !/^sub_[a-zA-Z0-9_]+$/.test(binding)) return;
  const buyer = cleanEmail(input.buyer);
  if (!buyer) return;
  const claimKey = "partner:claim:" + input.reference;
  const existing = await read("GET", claimKey);
  let ticket: Ticket;
  if (typeof existing === "string") {
    const claim = JSON.parse(existing);
    if (claim.binding !== binding) return;
    ticket = claim.ticket;
  } else {
    const raw = await read("GET", ticketKey(input.reference));
    if (typeof raw !== "string") return;
    ticket = JSON.parse(raw);
    const checkout = input.created * 1000;
    if (!Number.isFinite(checkout) || checkout < ticket.created - 60000 || checkout > ticket.created + 86400000) return;
  }
  if (ticket.live !== input.live || ticket.plan !== input.plan || ticket.bps !== PARTNER_BPS ||
      !visitorPattern.test(ticket.visitor)) return;
  const owner = await creator(ticket.code);
  if (!owner) return;
  const adult = adultKey(buyer);
  const blocked = mailbox(owner) === mailbox(buyer) || await read("GET", "slpacct:" + buyer) !== null ||
    await read("GET", denyKey(ticket.visitor)) !== null || await knownClient(adult);
  const claim = JSON.stringify({ binding, ticket });
  // Consume ineligible tickets too. No retry may attach a second buyer.
  if (!existing && await read("SET", claimKey, claim, "NX") !== "OK" && await read("GET", claimKey) !== claim) return;
  if (blocked) {
    await read("SET", denyKey(ticket.visitor), "1");
    return;
  }
  const sale: Sale = { code: ticket.code, ref: input.ref, visitor: ticket.visitor, adult, plan: input.plan,
    live: input.live, bps: ticket.bps, gross: input.gross, charged: input.charged, at: Date.now() };
  const key = saleKey(input.ref);
  // A retry repairs either index without overwriting a decision or a payment.
  if (await read("SET", key, JSON.stringify(sale), "NX") !== "OK") {
    const raw = await read("GET", key);
    if (typeof raw !== "string") throw new Error("missing partner sale");
    const prior: Sale = JSON.parse(raw);
    if (prior.code !== sale.code || prior.adult !== adult || prior.live !== sale.live) return;
    sale.at = prior.at;
  }
  await read("ZADD", index(sale.live, sale.code), sale.at, input.ref);
  await read("ZADD", index(sale.live), sale.at, input.ref);
}

// Charge.amount_refunded is cumulative. Remember the largest refund seen,
// including a refund or dispute that arrived before checkout. No reversal
// can turn a dispute back into a payable commission automatically.
const REFUND = `-- partner:refund
local prev = tonumber(redis.call("GET", KEYS[1]) or "0")
if tonumber(ARGV[1]) > prev then redis.call("SET", KEYS[1], ARGV[1]) end
return 1`;

export async function reverseCommission(ref: string, amount: number, live: boolean) {
  if (isLive() !== live || !validRef.test(ref) || !Number.isSafeInteger(amount) || amount <= 0) return;
  if (!partnersOn() && (await read("GET", saleKey(ref))) === null) return;
  await read("EVAL", REFUND, 1, refundKey(ref), amount);
}

// The refund may arrive before its sale. Store the largest tax-inclusive
// amount unchanged, then apportion it using the original payment at read time.
// A single-product checkout has one pre-tax fraction. Calculate the commission
// in integer arithmetic and round to cents only once per payment.
function commission(sale: Sale, refunded: number) {
  const charged = BigInt(sale.charged ?? sale.gross);
  const remaining = charged - BigInt(refunded);
  if (remaining <= 0n) return 0;
  const denominator = charged * 10000n;
  const numerator = BigInt(sale.gross) * BigInt(sale.bps) * remaining;
  return Number((numerator + denominator / 2n) / denominator);
}

function assess(sale: Sale, markers: unknown[]) {
  const [refund, familyRefunded, care, client] = markers;
  const refunded = Number(refund || 0);
  const blocked = familyRefunded || care || client || sale.rejectedAt || refunded === Number.MAX_SAFE_INTEGER;
  const recoveredCents = sale.recoveredCents ?? 0;
  const base = { ref: sale.ref, plan: sale.plan, at: sale.at, recoveredCents };
  // Legacy timestamp-only recoveries have no known recovered amount. Legacy
  // partial refunds lack a tax basis. Never guess a payment or collect twice.
  if ((sale.recoveredAt && sale.recoveredCents == null) ||
      (refunded && !blocked && sale.charged == null)) {
    return { ...base, state: "reconcile", cents: 0, retainedCents: 0 };
  }
  const due = blocked ? 0 : commission(sale, refunded);
  const retainedCents = Math.max(0, (sale.paid || 0) - recoveredCents);
  const recovery = Math.max(0, retainedCents - due);
  const state = recovery ? "recover" : recoveredCents ? "recovered" : sale.paid ? "paid" :
    !due ? "excluded" : sale.approved === due ? "ready" : "pending";
  // A payout under review contributes only the earned amount to totals.
  return { ...base, state, cents: recovery || recoveredCents || due, retainedCents: Math.min(retainedCents, due) };
}

const marks = (s: Sale) => [refundKey(s.ref), parentLifeRefundedKey(s.ref), denyKey(s.visitor), clientKey(s.adult)];
async function getMany(keys: string[]): Promise<unknown[]> {
  const rows = await read("MGET", ...keys);
  if (!Array.isArray(rows) || keys.length !== rows.length) throw new Error("incomplete ledger");
  return rows;
}

async function sales(code: string, offset: number, count: number) {
  const refs = await read("ZREVRANGE", index(isLive(), code), offset, offset + count - 1);
  if (!Array.isArray(refs)) throw new Error("incomplete payment index");
  if (!refs.length) return [];
  const raw = await getMany(refs.map(saleKey));
  const records = raw.map((s) => JSON.parse(String(s)) as Sale);
  if (records.some((r) => !r || r.live !== isLive() || (code !== "all" && code !== r.code))) throw new Error("invalid sale");
  const flags = await getMany(records.flatMap(marks));
  return records.map((s, i) => ({ ...assess(s, flags.slice(4*i, 4*i+4)), code: s.code }));
}

export async function partnerTotals(code: string) {
  const totals = { sales: 0, pendingCents: 0, readyCents: 0, paidCents: 0 };
  if (!code) return totals;
  for (let offset = 0; ; offset += 100) {
    const rows = await sales(code, offset, 100);
    for (const row of rows) {
      if (row.state === "pending") totals.pendingCents += row.cents;
      else if (row.state === "ready") totals.readyCents += row.cents;
      else if (row.retainedCents > 0) totals.paidCents += row.retainedCents;
      else continue;
      totals.sales++;
    }
    if (rows.length < 100) break;
  }
  return totals;
}

export async function reviewRows(offset: number) {
  const rows = await sales("all", offset, 26);
  const owners = new Map<string, string>();
  for (const row of rows) {
    if (!owners.has(row.code)) owners.set(row.code, await creator(row.code));
  }
  return { more: rows.length > 25, rows: rows.slice(0, 25).map(({ code, ...row }) => ({
    ...row, email: owners.get(code) || "", live: isLive(),
  })) };
}

// The sale and all exclusion checks must still match at the write itself.
// Never transfer money here. The founder records an external payment once.
const DECIDE = `-- partner:decide
if redis.call("GET", KEYS[1]) ~= ARGV[1] then return 0 end
if (redis.call("GET", KEYS[2]) or "0") ~= ARGV[2] then return 0 end
if redis.call("GET", KEYS[6]) ~= ARGV[3] then return 0 end
if ARGV[5] == "payable" then
  for i = 3, 5 do if redis.call("EXISTS", KEYS[i]) == 1 then return 0 end end
end
redis.call("SET", KEYS[1], ARGV[4])
return 1`;

export async function decide(ref: string, action: string, checked: boolean, expected?: number, priorRecovered?: number) {
  if (!validRef.test(ref) || !checked) return false;
  const raw = await read("GET", saleKey(ref));
  if (typeof raw !== "string") return false;
  const sale: Sale = JSON.parse(raw);
  if (sale.live !== isLive() || sale.ref !== ref) return false;
  const email = await creator(sale.code);
  if (!email) return false;
  const flags = await getMany(marks(sale));
  const { state, cents } = assess(sale, flags);
  if (expected !== undefined && cents !== expected) return false;
  const payable = action === "approve" || action === "paid";
  if (payable && (await knownClient(sale.adult) || adultKey(email) === sale.adult)) return false;
  if (action === "approve" && state === "pending") {
    sale.approvedAt = Date.now();
    sale.approved = cents;
  } else if (action === "paid" && state === "ready") {
    sale.paidAt = Date.now();
    sale.paid = cents;
  } else if (action === "reject" && (state === "pending" || state === "ready")) {
    sale.rejectedAt = Date.now();
    // Exclude any later renewals from the same buyer.
    await read("SET", clientKey(sale.adult), "1");
  } else if (action === "recovered" && state === "recover") {
    // Consecutive refunds may have identical amounts. The previous recovered
    // balance binds the confirmation to the exact review the founder saw.
    if (priorRecovered !== (sale.recoveredCents ?? 0)) return false;
    sale.recoveredCents = priorRecovered + cents;
    sale.recoveredAt = Date.now();
  } else return false;
  return (await read("EVAL", DECIDE, 6, saleKey(ref), ...marks(sale), "partner:owner:" + sale.code,
    raw, String(flags[0] || 0), email, JSON.stringify(sale), payable ? "payable" : "audit")) === 1;
}
