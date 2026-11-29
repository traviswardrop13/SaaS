import { parentCheckoutStartUrl } from "@/lib/parentOffer";
import { approvedHtml } from "./approvedHtml";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

function attr(value: string): string {
  return value.replace(/[&<>"']/g, ch => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[ch]!));
}

export async function GET() {
  // Ignore the request URL entirely. Only trusted server configuration
  // chooses the checkout host; this page never accepts a payment itself.
  const url = parentCheckoutStartUrl();
  const active = url
    ? '<a class="btn" href="' + attr(url) + '" aria-describedby="checkout-status">Get Sona Premium for $27</a>'
    : '<button class="btn" type="button" disabled aria-describedby="checkout-status">Get Sona Premium for $27</button>';
  const html = approvedHtml
    .replace("@@STATUS_BADGE@@", url ? "Family offer" : "Checkout closed")
    .replace("@@HERO_BUTTON@@", url ? active : '<a class="btn" href="#family-offer">See the $27 family offer</a>')
    .replace("@@OFFER_BUTTON@@", active)
    .replace("@@CHECKOUT_STATUS@@", url
      ? "Verify your parent email, then pay securely through Stripe."
      : "This offer is not currently open for checkout.");
  return new Response(html, {
    headers: {
      "Content-Type": "text/html; charset=utf-8",
      "Cache-Control": "no-store, max-age=0",
      "X-Robots-Tag": "noindex, nofollow",
      "Referrer-Policy": "no-referrer",
      "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; img-src data:; font-src data:; frame-ancestors 'none'; form-action 'none'; base-uri 'none'",
    },
  });
}
