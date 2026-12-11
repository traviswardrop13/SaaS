import { APP_URL } from "@/lib/nurture";
import { sendMail } from "@/lib/mail";
import { hashToken, randomToken } from "@/lib/slpAuth";
import { cleanEmail, type GrantKv } from "@/lib/stripePurchase";

/**
 * THE EMAIL AFTER A PARENT PAYS ON STRIPE (10 Dec 2026). One welcome per
 * payment, through Resend, from Rachel. It carries a single-use link that
 * turns Sona on in the browser that opens it, and the steps for the iPhone
 * and iPad app, which keeps its own storage and cannot be signed in by a
 * link opened in Mail. The message never carries a secret the buyer would have to type.
 *
 * The mark `parentmail:<payment>` is a random value while one send is in
 * flight and "sent" for a year after. Stripe retries the same event; a
 * second delivery finds it sent. A send that did not go gives the mark
 * back, so the retry can send. The link itself is chosen once per payment
 * and kept: a timeout can mean Resend already delivered it, and the retry
 * must send that same link (the same idempotency key, the same body).
 */

export const PARENT_LINK_DAYS = 7;
export const PARENT_LINK_SEC = PARENT_LINK_DAYS * 86400;
export const parentMailKey = (ref: string) => "parentmail:" + ref;
export const parentTokKey = (token: string) => "parenttok:" + hashToken(token);
/** The link for this payment, kept so a retry sends the same URL Resend may already have delivered. */
export const parentLinkTokenKey = (ref: string) => "parentmail:token:" + ref;

const HOLD_SEC = 120;
const KEEP_SEC = 365 * 86400;
const RELEASE = `-- parentmail:release
if redis.call("GET", KEYS[1]) == ARGV[1] then return redis.call("DEL", KEYS[1]) end
return 0`;

const FROM = "Rachel from Sona <rachel@speaksona.com>";
const REPLY = "rachel@speaksona.com";

export type ParentMail = "sent" | "already" | "busy" | "failed" | "off";

function esc(s: string): string {
  return s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c] as string));
}

function letter(email: string, link: string): { html: string; text: string } {
  const days = String(PARENT_LINK_DAYS);
  const html =
    `<div style="font-family:system-ui,Segoe UI,Roboto,sans-serif;font-size:15px;color:#16384f;line-height:1.6;max-width:520px;">` +
    `<p>Hi,</p>` +
    `<p>Thank you for getting Sona. Lifetime access is on for <b>${esc(email)}</b>. One payment, and nothing renews.</p>` +
    `<p><b>On an iPhone or iPad</b></p>` +
    `<ol style="padding-left:18px;">` +
    `<li>Open the Sona app. If it is not on the device yet, <a href="${APP_URL}">get it from the App Store</a>.</li>` +
    `<li>Go to Settings.</li>` +
    `<li>Tap Restore, enter ${esc(email)}, and tap Restore access.</li>` +
    `</ol>` +
    `<p>The app keeps its own sign-in. A link opened from Mail does not sign the app in.</p>` +
    `<p><b>On a computer</b></p>` +
    `<p><a href="${esc(link)}" style="display:inline-block;background:#0e9c99;color:#fff;font-weight:700;text-decoration:none;padding:14px 26px;border-radius:12px;font-size:16px;">Open Sona in this browser</a></p>` +
    `<p style="color:#46627a;font-size:13px;">That link works once and expires in ${days} days. After that, use Settings and Restore with the same email. If you did not pay for Sona, you can ignore this email.</p>` +
    `<p>— Rachel</p>` +
    `</div>`;
  const text =
    "Hi,\n\n" +
    "Thank you for getting Sona. Lifetime access is on for " + email + ". One payment, and nothing renews.\n\n" +
    "On an iPhone or iPad\n" +
    "1. Open the Sona app. If it is not on the device yet, get it from the App Store:\n" + APP_URL + "\n" +
    "2. Go to Settings.\n" +
    "3. Tap Restore, enter " + email + ", and tap Restore access.\n\n" +
    "The app keeps its own sign-in. A link opened from Mail does not sign the app in.\n\n" +
    "On a computer, open this link to turn Sona on in that browser:\n" + link + "\n\n" +
    "That link works once and expires in " + days + " days. After that, use Settings and Restore with the same email. If you did not pay for Sona, you can ignore this email.\n\n" +
    "— Rachel\n";
  return { html, text };
}

/**
 * Email the buyer how to open Sona. The grant is already stored by the
 * caller, so Restore works even if this send has to be tried again.
 * "off" means Resend is not configured.
 */
export async function sendParentLifetimeMail(o: {
  email: string; ref: string; origin: string; kv: GrantKv;
}): Promise<ParentMail> {
  const email = cleanEmail(o.email);
  if (!email || !o.ref) return "failed";
  if (!(process.env.RESEND_API_KEY || "").trim()) return "off";
  const kv = o.kv;
  const key = parentMailKey(o.ref);
  const mine = randomToken();
  const took = await kv(["SET", key, mine, "NX", "EX", HOLD_SEC]);
  if (took === undefined) return "failed";
  if (took !== "OK") return (await kv(["GET", key])) === "sent" ? "already" : "busy";
  const giveBack = async (): Promise<ParentMail> => {
    try { await kv(["EVAL", RELEASE, 1, key, mine]); } catch { /* the hold runs out */ }
    return "failed";
  };
  // One link per payment. A failed or timed-out send must not delete it:
  // Resend may already have delivered that URL, and the idempotency key
  // would return that same email on the retry.
  const kept = await kv(["GET", parentLinkTokenKey(o.ref)]);
  if (kept === undefined) return giveBack();
  let token = typeof kept === "string" ? kept : "";
  if (!token) {
    token = randomToken();
    if ((await kv(["SET", parentTokKey(token), email, "EX", PARENT_LINK_SEC])) !== "OK") return giveBack();
    if ((await kv(["SET", parentLinkTokenKey(o.ref), token, "EX", PARENT_LINK_SEC])) !== "OK") return giveBack();
  }
  const link = o.origin.replace(/\/$/, "") + "/api/family/welcome?token=" + encodeURIComponent(token);
  const body = letter(email, link);
  try {
    const r = await sendMail({
      from: FROM,
      replyTo: REPLY,
      to: email,
      subject: "Your Sona access is ready",
      html: body.html,
      text: body.text,
      idempotencyKey: "lifetime-" + o.ref.slice(0, 200),
    }, { channel: "resend" });
    if (!r.ok) return giveBack();
  } catch {
    return giveBack();
  }
  await kv(["SET", key, "sent", "EX", KEEP_SEC]);
  return "sent";
}
