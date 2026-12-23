# Stripe checkout — setup (5 minutes)

The web subscription flow is fully built. It just needs your Stripe keys to go
live. Charging on the web (not in-app) keeps ~97% of revenue vs. Apple's cut.

## What's already built

- **`/subscribe`** — plan summary ($99/mo, 7-day trial) + email → secure checkout.
- **`/api/checkout`** — creates a Stripe Checkout Session (subscription).
- **`/subscribe/success`** — post-payment confirmation → onboarding.
- **`/api/subscription?email=…`** — returns `{ active }` so the app can gate
  access. Stripe is the source of truth, so no database is needed for the MVP.

The landing page **"Start 7-day free trial"** button links to `/subscribe`.

## Step 1 — get your keys

1. Create/log in at <https://dashboard.stripe.com>.
2. Start in **Test mode** (toggle, top right).
3. **Developers → API keys** → copy the **Secret key** (`sk_test_…`).

## Step 2 — add env vars in Vercel

Project **sona → Settings → Environment Variables** (Production **and** Preview):

| Name | Value | Required |
| --- | --- | --- |
| `STRIPE_SECRET_KEY` | `sk_test_…` (then `sk_live_…` for real charges) | ✅ |
| `NEXT_PUBLIC_SITE_URL` | your site URL, e.g. `https://getsona.com` | optional* |
| `STRIPE_PRICE_ID` | a Price ID, if you'd rather manage the price in Stripe | optional |
| `STRIPE_PRICE_ID_SLP_PRO` | a **monthly $19.99** Price for "Sona Pro" (below) | optional |
| `STRIPE_PRICE_ID_SLP_CLINIC` | a **monthly $99** Price for "Sona Clinic" (below; hidden from sale since 18 Nov 2026, so not needed yet) | optional |
| `STRIPE_PRICE_ID_SLP_SELF` | a yearly **$59.99** Price for "Sona Premium for you" (retired from sale 12 Nov 2026; no longer read) | — |
| `STRIPE_PRICE_ID_SLP_CASELOAD_ADDON` | a yearly **$59.99** Price for "Sona Premium for your caseload" (retired from sale 12 Nov 2026; no longer read) | — |
| `STRIPE_PORTAL_CONFIG_CASELOAD` | a billing-portal configuration id (`bpc_…`) for the clinician plans — only if you'd rather make it yourself (below) | optional |

`STRIPE_PRICE_ID_SLP_CASELOAD` (the old **$79.99** Price) is no longer read.
If it is set in Vercel, it can stay or go: the code ignores it, so it can
never charge $79.99 under a page that says $59.99.

\*If unset, success/cancel redirects use the request origin, which is fine.

Then **push any commit** (or redeploy) so the new vars take effect.

## Step 3 — test it

1. Open `/subscribe`, enter an email, click **Start free trial**.
2. On Stripe's checkout, use test card **`4242 4242 4242 4242`**, any future
   expiry, any CVC/ZIP.
3. You'll land on `/subscribe/success`. The subscription shows in your Stripe
   Dashboard, and `/api/subscription?email=<that email>` returns `{ active:true }`.

## Going live

- Flip Stripe to **Live mode**, swap `STRIPE_SECRET_KEY` to the `sk_live_…` key.
- Optional but recommended later: a webhook (`checkout.session.completed`,
  `customer.subscription.updated/deleted`) if you move to a real accounts DB.
  For now, live lookups via `/api/subscription` are enough to gate access.

## Sona Pro — the clinician plan on sale (12 Nov 2026)

**$19.99 a month**, chosen on the website (`/plans`) and paid on Stripe's
checkout (`POST /api/slp/plan { plan: "pro" }`). **The dashboard sells
nothing** (Travis, 18 Nov 2026: "they dont purcahse in the dashboard. just
on the site"): it has no plan page, prices or plan cards. A clinician who
picked a plan on `/plans`, or a brand-new account, goes from the emailed
sign-in link straight to this checkout (TRIALGO1); a locked account sees one
screen pointing to `/plans#pricing`. Stripe's success and cancel return to
`/slp.html…#premium`, which the dashboard reads. A paying clinician's
**Manage billing** is in the dashboard's Settings, on the web. It turns on
the clinician's dashboard (every account made from 12 Nov 2026 needs it, the
13 to 17 Nov free-dashboard signups included since 17 Nov 2026), every game
on their own phone, and every game for every family on their link, with no
cap on families. Stamped `plan: slp-pro`.

- **A 14-day free trial, once per clinician, card up front.** Checkout sets
  `trial_period_days: 14` and asks for a card; Stripe charges $19.99 when the
  trial ends unless they cancel, and a trial that ends with no card cancels.
  A clinician who has ever had a Pro **or Clinic** subscription gets no
  second trial: one trial per clinician, across both plans.
- **Nothing to create to start selling.** Checkout uses an inline monthly
  price (1999 USD) from `lib/caseload.ts`, the same constant every page
  prints. For tidy product reports, create a monthly $19.99 Price and set
  `STRIPE_PRICE_ID_SLP_PRO` — it must be exactly $19.99/month, or the pages
  and the charge disagree. Don't put a trial on the Price itself: the code
  adds it, once.
- **Cancel = end of the paid month** (or of the trial), through the same
  billing-page configuration as below.
- **A free month for someone you choose:** make a Stripe coupon (100% off,
  duration "once" or "repeating"); checkout already accepts promotion codes.

## Sona Clinic — a practice's plan (17 Nov 2026; HIDDEN since 18 Nov 2026)

**Not on sale** (Travis, 18 Nov 2026: "hide it for now"). While
`CLINIC_ON` is `false` (`lib/caseload.ts`, and `var CLINIC_ON` in
`public/for-slps.html`), `/api/slp/plan` refuses a Clinic checkout and
creates nothing, so there is nothing to set up in Stripe yet; what follows
is for the day it is switched on.

**$99 a month**, bought by a practice owner on the website (`/plans`, then
`POST /api/slp/plan { plan: "clinic" }`). Every clinician the owner adds (up
to 25, the owner included) gets what Sona Pro gives once they accept the
emailed invite; the owner sees two numbers per clinician, never a child.

- **The stamps are the plan.** The session and the subscription carry
  `metadata.plan = "slp-clinic"` and `metadata.slp = <the owner's email>`,
  and **never `tier`** (only `tier: charter` counts toward the 50 charter
  spots). Who is on the team is kept by Sona, not in Stripe: never add
  members' emails to the subscription. Don't edit the stamps by hand.
- **The same trial as Pro:** 14 days, card up front, once per clinician
  across both plans; a trial that ends with no card cancels.
- **Nothing to create to start selling.** Checkout uses an inline monthly
  price (9900 USD) from `lib/caseload.ts`. For tidy reports, create a
  monthly $99 Price and set `STRIPE_PRICE_ID_SLP_CLINIC`. It must be
  **exactly $99/month** — not $100, not per seat, no quantity — or the pages
  and the charge disagree. No trial on the Price itself: the code adds it.
- **Pro → Clinic is a second subscription, then cancel Pro.** The billing
  portal cannot switch one plan for the other, so a Pro holder who buys
  Clinic gets a second subscription on the same customer, and the dashboard
  tells them to cancel Sona Pro in Manage billing once Sona Clinic is on.
  Refund an overlap by hand if you choose to.
- **Only the owner has Manage billing.** It opens the same caseload portal
  configuration as below (cancel at period end), so a cancelled Clinic plan
  keeps every clinician and their families covered to the end of the month
  paid for. A member who presses it is told "Your clinic's owner manages
  billing for Sona Clinic."
- **More than 25 clinicians:** the page says to email; it is a manual job
  (there is no seat setting in Stripe).

## The yearly clinician plans (24 Sep 2026; re-priced 29 Sep 2026; retired from sale 12 Nov 2026)

No longer sold — the checkout refuses them — but every subscription bought
keeps renewing at its price, and keeps covering what it covered, until the
clinician cancels it. Nothing to do in Stripe.


Two yearly plans, **no trial**, bought by a clinician from their dashboard
(`/slp.html#premium`, or the Premium card in Settings → `POST /api/slp/plan`):

- **"Sona Premium for you", $59.99 a year** — every game on the clinician's
  own phone or tablet. Stamped `plan: slp-self`.
- **"Sona Premium for your caseload", $59.99 a year more** — every family who
  joins through that clinician's link gets Premium. Sold only once the
  clinician's own Premium is on. Stamped `plan: slp-caseload`, `addon: "1"`,
  and bought under the same Stripe customer, so Manage billing shows both.

Caseload subscriptions bought before 29 Sep 2026 ($79.99, no `addon` stamp)
keep renewing at $79.99 and keep covering the clinician's own phone. Nothing
to do in Stripe for them.

- **Nothing to create to start selling.** Checkout uses inline yearly prices
  (5999 USD each) from `lib/caseload.ts`, the same constants every page
  prints. If you want Stripe's product reports tidy, create yearly $59.99
  Prices and set `STRIPE_PRICE_ID_SLP_SELF` and
  `STRIPE_PRICE_ID_SLP_CASELOAD_ADDON` — each must be exactly $59.99/year, or
  the pages and the charge disagree.
- **The billing page cancels at period end, by construction.** The dashboard's
  **Manage billing** button (`POST /api/slp/plan/portal`) opens Stripe's
  billing portal under the caseload's OWN configuration — cancel **at the end
  of the billing period**, update payment method, invoice history — which the
  code creates on the first press and reuses after (`openCaseloadPortal()` in
  `lib/caseload.ts`; one per Stripe mode, live and test). Nothing to set up.
  Set `STRIPE_PORTAL_CONFIG_CASELOAD` only if you want to make that
  configuration yourself; if you do, its cancellation must be "At the end of
  the billing period". This is load-bearing: the Terms promise families keep
  Premium to the end of the paid year, and that is true only because Stripe
  keeps the subscription active until then. "Cancel immediately" would take a
  caseload's games away the same day.
- **Still set the default portal to cancel at period end** (Stripe →
  Settings → Billing → Customer portal). The family billing page uses it, and
  so does Manage billing whenever Stripe will not create or accept the
  caseload configuration (it was deleted in the dashboard, say — the code logs
  it and opens the default rather than a dead button) — so a cancel there must
  not be immediate either.
- **The stamps are the plan.** The session and the subscription carry
  `metadata.plan` (`"slp-self"` or `"slp-caseload"`), `metadata.slp =
  <clinician email>` and, on a caseload sold from 29 Sep, `metadata.addon =
  "1"` — and never `tier`: only `tier: charter` counts toward the 50 charter
  spots. Don't edit them by hand; coverage is read from them.
- **Web only.** There is no App Store product for any clinician plan (these,
  Sona Pro or Sona Clinic), and there should not be one (`NATIVE.md`).

## Notes

- The price ($99/mo) and 7-day trial are set in `app/api/checkout/route.ts`.
- Email is the account key for the MVP. When you add real logins later, store the
  Stripe customer ID alongside the user and gate on that instead.

## When someone pays, they get a login (10 Dec 2026)

A parent who pays the **$27 lifetime** payment link, and a clinician who pays
for **Sona Pro** without already being signed in, get an email from Rachel
(`rachel@speaksona.com`, through Resend) telling them how to open Sona. No
password is emailed.

The live parent link is
[buy.stripe.com/5kQcN5f8P0b9bi57Jiebu01](https://buy.stripe.com/5kQcN5f8P0b9bi57Jiebu01)
(`plink_1UlFeaEg0RAWkp6ZTdItxVnH`, product `prod_ViHc2rxApucCcP`, price
`price_1Ugr3MEg0RAWkp6ZqwJq9gQt`). The buyer is always the email they type at Stripe.
A [payment link parameter](https://docs.stripe.com/payment-links/url-parameters)
can carry a public-post reference. It never grants access.

**What the parent gets.** Sona remembers that email (`parentlife:<email>`).
On an iPhone or iPad they open the Sona app, go to Settings, tap Restore,
and enter that email. The email also has a one-time link (7 days) that turns
Sona on in the browser that opens it. The app and the browser do not share
a sign-in, so the link alone does not open the iPad app.

**What the clinician gets.** The subscription is stamped `plan: slp-pro` and
`slp: <their email>`. The email is the same sign-in link as /plans. Opening
it creates their dashboard account if they don't have one, or signs them
into the account they already have. The account is not created before they
open the link: that is the same inbox check as the sign-in page. A clinician
who bought from the dashboard while signed in is not emailed again.

### Webhook events to add

Stripe → Developers → Webhooks → the endpoint that is already
`https://app.speaksona.com/api/stripe/webhook`. Add:

| Event | Why |
| --- | --- |
| `checkout.session.completed` | Required. A payment link finishes here. |
| `checkout.session.async_payment_succeeded` | A delayed payment method (bank debit) that is not paid at the first event. |
| `charge.refunded` | A full refund of the $27 payment turns the access off. |

Leave the events that are already there (`customer.subscription.created`,
`customer.subscription.updated`, `customer.subscription.deleted`,
`invoice.paid`). Do not create a second endpoint.

### Env vars

| Name | Value | Required |
| --- | --- | --- |
| `STRIPE_WEBHOOK_SECRET` | the endpoint's `whsec_…` | already required |
| `STRIPE_SECRET_KEY` | `sk_live_…` (or `sk_test_…` on a preview) | already required. Used to read line items and to stamp a Sona Pro subscription that arrived without the buyer's email. |
| `RESEND_API_KEY` | Resend's key | already required. The parent's welcome is sent by Resend even if GoHighLevel is also configured. |
| `RESEND_FROM` | optional. The welcome uses `Rachel from Sona <rachel@speaksona.com>` itself. | |
| `SLP_AUTH_SECRET` | already required for clinician sign-in | the Sona Pro link is signed with it |
| `STRIPE_LIFETIME_IDS` | comma-separated `prod_…`, `price_…`, `plink_…` | optional. Unset, the live $27 product, price and payment link above are recognized. Set it to add a **test-mode** price or link (test and live ids are different). Set it to empty to turn that list off. A Checkout Session with metadata `plan` = `parent-lifetime` matches either way. |
| `STRIPE_WEBHOOK_TEST` | `1` | only if you point Stripe's **test mode** at the **production** deployment. Test-mode events are ignored there otherwise. A preview deployment accepts them without this. |

Redeploy after changing any of these.

### How to test in Stripe test mode

1. In a preview deployment (or locally with `stripe listen --forward-to localhost:3000/api/stripe/webhook`), use test keys. Do not point test mode at production unless `STRIPE_WEBHOOK_TEST=1` is set.
2. Create a test-mode payment link for a one-time price, and either put its price, product and link ids in `STRIPE_LIFETIME_IDS`, or set the payment link's metadata `plan` to `parent-lifetime`.
3. Pay with card `4242 4242 4242 4242`. The Dashboard shows the payment. The buyer gets one email from `rachel@speaksona.com`.
4. Open the link in the email, tap the button, and Sona is on in that browser. Open it a second time and it says the link expired.
5. In the app (or on the site), Settings → Restore, enter the same email. Access comes back. A different email does not.
6. Refund the payment in full in the Stripe Dashboard. Restore for that email no longer finds access.
7. For Sona Pro, pay with a test subscription whose metadata `plan` is `slp-pro` (or whose product id is in `STRIPE_PRO_PRODUCT_IDS`) and whose buyer was not already signed in. They get one sign-in email. Opening it creates the dashboard account, or signs into the one they have. A second delivery of the same webhook does not send a second email. A purchase made while signed in on the dashboard does not send one.
8. The `/discount` weekend checkout is the same Sona Pro subscription with coupon `sona-pro-bf-2026` (metadata `offer: bf-2026`, $9.99 for 3 months, then the regular price). It gets the same sign-in email. The link is `https://app.speaksona.com/api/slp/auth/verify?token=…` (not a password). Opening it and pressing the button sets the dashboard cookie and lands on the dashboard. The email also points at `/slp-login.html` on that same host, which is the sign-in page (`www.speaksona.com/slp-login.html` while both hosts serve the app). A link that has already been used says so and sends them there for a fresh one.

## Parent affiliates

Leave `SONA_PARTNERS` unset for ordinary deployments. Enable it with `SONA_PARTNERS=1` only in an isolated review environment with test data, Stripe test keys and a test webhook secret until the screens and terms have been reviewed. Never pay a test commission.

The separate Refer 3 SLPs program continues using the existing `sona-pro-refer-3` coupon. The parent affiliate feature neither adds another discount nor changes clinician rewards.

- Use a stable, private `SONA_PARTNER_SECRET` for matching adult checkout addresses, or keep the existing dedicated `SLP_AUTH_SECRET` stable. Rotating the hashing key requires a matching-data migration. Keep all existing webhook events, including `invoice.paid`, both checkout success events and `charge.refunded`. Add `charge.dispute.created`. Retest signed event delivery after changing the endpoint.
- For a test of the existing one-time offer, set `SONA_PARTNER_TEST_LINK_ID`, `SONA_PARTNER_TEST_LINK_URL` and include that test link ID in `STRIPE_LIFETIME_IDS`. Match the $27 USD one-time offer. Production uses the lifetime link documented above. No renewal exists for this product.
- To offer a recurring plan instead, use an approved, dedicated parent Stripe Payment Link with a single USD recurring price. Set `SONA_PARENT_SUB_LINK_ID`, `SONA_PARENT_SUB_LINK_URL`, `SONA_PARENT_SUB_CENTS` and `SONA_PARENT_SUB_INTERVAL` (month or year) to that exact offer. Verify price, interval, cancellation, email and Restore end to end. New subscription checkout requires the existing WEB_SALES switch and paid family mode. Do not enable other website sales to test this. Keep the mapping for existing renewals. Do not repoint a live link to another product. Apple purchases cannot use a Stripe reference.
- Creator checkout uses the signed-in clinician's separate public link and an opaque checkout reference. Only a paid, eligible Stripe transaction earns 40% of the net amount before tax, rounded per payment. A new transaction on the same verified subscription counts again. Trials and uncollected amounts earn nothing. A partial refund reduces the commission, a full refund or dispute blocks it. A refund after settlement appears as a recovery.
- On the founder Leads page, verify the public post and that the family is outside the creator's entire client base before approval. Use the payment link to check Stripe privately. Never send buyer or child details to a creator. Exclude clients. Leave uncertain cases pending. Client sessions, family links and known clinician-join opt-ins block credit. Historical rosters deliberately lack parent email addresses. A different device or address and an offline care relationship cannot always be matched automatically.
- For lifetime and recurring payments, Sona applies the cumulative refund proportionally to the pre-tax amount. For example, refunding $55 of a $110 payment that included $10 tax leaves $50 eligible for commission. Full refunds and disputes remove the entire commission. Record each recovery separately. Later reversals show only the balance still owed after previous recoveries. If the founder screen says **Check historical records**, an earlier entry lacks the original tax basis or the amount previously recovered. Reconcile it with Stripe and the external payment records before collecting or paying anything.
- Pay approved commissions separately and use **Record paid** once funds have been sent. It only records the action. Use the recovery action only after resolving a reversal. Avoid concurrent manual payouts for the same sale. The test environment has its own ledger and must never be paid.

Before turning the switch off, stop new promotions and reconcile outstanding commissions. Disabling the feature stops affiliate processing, including adjustments for refunds and disputes. Reconcile any missed events before resuming payments.
