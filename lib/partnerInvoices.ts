import Stripe from "stripe";
import { isClinicianPlan } from "@/lib/caseload";
import { read, reference, subscriptionOffer } from "@/lib/partners";
import { recordPayment } from "@/lib/partnerSales";
import { cleanEmail } from "@/lib/stripePurchase";
import { proProductIds } from "@/lib/stripeHook";

// The caller has verified the invoice.paid signature. Older webhook
// versions still carry these fields at the root instead of parent/payments.
type Legacy = {
  subscription?: string | Stripe.Subscription;
  subscription_details?: { metadata?: Stripe.Metadata };
  payment_intent?: string | Stripe.PaymentIntent | null;
  paid_out_of_band?: boolean;
  tax?: number | null;
  total_tax_amounts?: { amount: number }[];
};
type Offer = NonNullable<ReturnType<typeof subscriptionOffer>>;
type Checkout = {
  link: string; customer: string; price: string; cents: number; plan: string;
  reference: string; created: number;
};
const id = (value: string | {id: string} | null | undefined) => typeof value === "string" ? value : value?.id || "";
const clinician = (m?: Stripe.Metadata | null) => !!m?.slp || isClinicianPlan(m);
const KEEP = 400 * 86400;

function stripeClient() {
  const key = process.env.STRIPE_SECRET_KEY;
  if (!key) throw new Error("Stripe is unavailable");
  return new Stripe(key, { httpClient: Stripe.createFetchHttpClient(), timeout: 5000, maxNetworkRetries: 0 });
}

// Invoice metadata cannot identify a creator. An invoice may even arrive
// before checkout.session.completed. Ask Stripe for the originating session
// by subscription, then cache its immutable association without any email.
async function checkout(sub: string, offer: Offer, invoice: Stripe.Invoice): Promise<Checkout | null> {
  const key = "partner:checkout:" + (offer.live ? "live:" : "test:") + sub;
  const cached = await read("GET", key);
  if (typeof cached === "string") {
    const prior: Checkout = JSON.parse(cached);
    if (prior.link !== offer.id || prior.plan !== offer.recurring || prior.cents !== offer.priceCents ||
        !reference.test(prior.reference) || !Number.isSafeInteger(prior.created)) return null;
    await read("EXPIRE", key, KEEP);
    return prior;
  }
  const sessions = await stripeClient().checkout.sessions.list({
    subscription: sub, limit: 2, expand: ["data.line_items"],
  });
  const session = sessions.data[0];
  if (!session) {
    // A direct Stripe subscription has no Checkout Session. Allow time
    // for Stripe to link a brand-new checkout before treating it as direct.
    if (invoice.billing_reason === "subscription_create" && Date.now() / 1000 - invoice.created < 600) {
      throw new Error("Stripe checkout not yet available");
    }
    return null;
  }
  if (sessions.data.length !== 1 || sessions.has_more || session.mode !== "subscription" ||
      session.livemode !== offer.live || session.currency !== "usd" || id(session.subscription) !== sub ||
      id(session.payment_link) !== offer.id || clinician(session.metadata) ||
      !session.client_reference_id || !reference.test(session.client_reference_id) ||
      !Number.isSafeInteger(session.created) || session.created > invoice.created) return null;
  if (session.status === "expired") return null;
  if (session.status === "open" || session.payment_status === "unpaid") throw new Error("Stripe checkout pending");
  if (session.status !== "complete" || !["paid", "no_payment_required"].includes(session.payment_status)) return null;

  const items = session.line_items;
  if (!items) throw new Error("Stripe checkout items unavailable");
  const item = items.data[0], price = item?.price;
  const pro = proProductIds();
  if (items.has_more || items.data.length !== 1 || item.quantity !== 1 || !price ||
      price.currency !== "usd" || price.unit_amount !== offer.priceCents ||
      price.recurring?.interval !== offer.recurring || price.recurring.interval_count !== 1 ||
      pro.has(price.id) || pro.has(id(price.product)) || clinician(price.metadata)) return null;
  const entry = {
    link: offer.id, customer: id(session.customer), price: price.id, cents: price.unit_amount, plan: price.recurring.interval,
    reference: session.client_reference_id, created: session.created,
  };
  const json = JSON.stringify(entry);
  if (await read("SET", key, json, "NX", "EX", KEEP) !== "OK" && await read("GET", key) !== json) {
    throw new Error("Stripe checkout association changed");
  }
  return entry;
}

// This single-price checkout collects one payment. Never assign the whole
// invoice to one of several partial payments or an off-platform settlement.
async function paymentIntent(invoice: Stripe.Invoice & Legacy) {
  if (invoice.payment_intent) return id(invoice.payment_intent);
  const payments = invoice.payments && !invoice.payments.has_more ? invoice.payments :
    await stripeClient().invoicePayments.list({ invoice: invoice.id, status: "paid", limit: 2 });
  const paid = payments.data.filter(row => row.status === "paid");
  if (!paid.length) throw new Error("Stripe invoice payment pending");
  const row = paid[0];
  if (payments.has_more || paid.length !== 1 || row.livemode !== invoice.livemode ||
      row.currency !== invoice.currency || id(row.invoice) !== invoice.id ||
      row.amount_paid !== invoice.amount_paid || row.payment.type !== "payment_intent") return "";
  return id(row.payment.payment_intent);
}

export async function partnerInvoice(invoice: Stripe.Invoice, live: boolean): Promise<void> {
  const offer = subscriptionOffer();
  const old = invoice as Stripe.Invoice & Legacy;
  const details = invoice.parent?.subscription_details;
  const subscription = id(details?.subscription || old.subscription);
  const buyer = cleanEmail(invoice.customer_email);
  if (!offer || offer.live !== live || invoice.livemode !== live || invoice.status !== "paid" ||
      invoice.object !== "invoice" || invoice.currency !== "usd" || !buyer ||
      !/^in_[a-zA-Z0-9_]+$/.test(invoice.id) || invoice.collection_method === "send_invoice" ||
      !/^sub_[a-zA-Z0-9_]+$/.test(subscription) || !id(invoice.customer) ||
      (invoice.billing_reason !== "subscription_create" && invoice.billing_reason !== "subscription_cycle") ||
      old.paid_out_of_band || invoice.amount_paid_off_stripe || !Number.isSafeInteger(invoice.amount_paid) ||
      invoice.amount_paid <= 0 || clinician(invoice.metadata) || clinician(details?.metadata) ||
      clinician(old.subscription_details?.metadata)) return;

  const line = invoice.lines?.data?.[0] as Stripe.InvoiceLineItem & {
    price?: Stripe.Price; proration?: boolean; type?: string;
  };
  const item = line?.parent?.subscription_item_details;
  const price = id(line?.pricing?.price_details?.price || line?.price);
  if (!line || invoice.lines.has_more || invoice.lines.data.length !== 1 || line.quantity !== 1 ||
      line.currency !== "usd" || !price || clinician(line.metadata) || line.proration || item?.proration ||
      (!item && line.type !== "subscription") || id(item?.subscription || line.subscription) !== subscription) return;

  // Discounts are already included in total_excluding_tax. Never commission
  // taxes, credits applied from account balance, or a carried-forward debt.
  const tax = invoice.total_excluding_tax != null ? invoice.total - invoice.total_excluding_tax :
    old.tax ?? (invoice.total_taxes ?? old.total_tax_amounts ?? []).reduce((sum, row) => sum + row.amount, 0);
  const net = invoice.total - tax;
  const gross = Math.min(net, invoice.amount_paid - tax);
  if (!Number.isSafeInteger(tax) || tax < 0 || !Number.isSafeInteger(gross) || gross <= 0 || gross > offer.priceCents) return;

  const session = await checkout(subscription, offer, invoice);
  if (!session || session.price !== price || session.customer !== id(invoice.customer)) return;
  const ref = await paymentIntent(old);
  if (!/^pi_[a-zA-Z0-9_]+$/.test(ref)) return;
  // The ledger binds one ticket to this subscription and deduplicates by
  // PI, including redeliveries with a different event ID. Failures propagate
  // so Stripe retries rather than losing the payment or blocking renewals.
  await recordPayment({ ref, buyer, reference: session.reference, live, gross,
    charged: invoice.amount_paid, plan: offer.recurring, subscription, created: session.created });
}
