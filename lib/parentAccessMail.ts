/** One transactional access email, independent of campaign/sales delivery. */
type KV = (cmd: (string | number)[]) => Promise<unknown>;
const RETRY_MS = 23 * 60 * 60 * 1000;
const SUBJECT = "Your lifetime Sona Premium access is ready";
const TEXT = [
  "Thanks for getting Sona Premium for your family. Your one-time purchase is complete.",
  "To unlock Premium:",
  "1. Open Sona Speech on your iPhone or iPad.",
  "2. In Grown-ups → Settings, choose “Sign in to restore web-purchased Premium”.",
  "3. Use this same email address and request a fresh sign-in code.",
  "Use these steps again if you reinstall Sona or set it up on a new device. You don’t need to buy it again.",
].join("\n\n");
const BODY = "<p>Thanks for getting Sona Premium for your family. Your one-time purchase is complete.</p>" +
  "<p>To unlock Premium:</p><ol><li>Open Sona Speech on your iPhone or iPad.</li>" +
  "<li>In <strong>Grown-ups → Settings</strong>, choose <strong>Sign in to restore web-purchased Premium</strong>.</li>" +
  "<li>Use this same email address and request a fresh sign-in code.</li></ol>" +
  "<p>Use these steps again if you reinstall Sona or set it up on a new device. You don’t need to buy it again.</p>";

export type ParentAccessMailer = { key: string; from: string };
export function accessMailConfig(): ParentAccessMailer {
  const key = (process.env.PARENT_PREMIUM_ACCESS_MAIL_KEY || "").trim();
  const from = (process.env.PARENT_PREMIUM_ACCESS_MAIL_FROM || "").trim();
  if (!/^re_[A-Za-z0-9_-]+$/.test(key) || !from || /[\r\n]/.test(from))
    throw new Error("Parent access email is not configured");
  return { key, from };
}

export async function sendPaidParentAccess(
  kv: KV, namespace: string, paymentId: string, address: string, mailer: ParentAccessMailer,
  fetcher: typeof fetch = fetch, now = Date.now(),
): Promise<void> {
  const mailKey = namespace + "access-email-v1:" + paymentId;
  // NX + read is safe against concurrent delivery. Do not expire this
  // marker: after Resend's 24-hour window, replay may duplicate the email.
  const claim = await kv(["SET", mailKey, String(now), "NX"]);
  if (claim !== "OK" && claim !== null) throw new Error("Parent email state unavailable");
  const stored = await kv(["GET", mailKey]);
  if (stored === "sent") return;
  if (typeof stored !== "string" || !/^\d{13}$/.test(stored) ||
      Number(stored) > now || now - Number(stored) >= RETRY_MS) {
    // A delayed event may be in the delivery-uncertain zone. Never resend
    // blindly. Provider retry creates an operational alert; reconcile in
    // Resend using the payment-scoped key before any manual resend.
    throw new Error("Parent access email requires delivery reconciliation");
  }
  const mode = namespace.includes(":live:") ? "live" : "test";
  const result = await fetcher("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: "Bearer " + mailer.key, "Content-Type": "application/json",
      "Idempotency-Key": "sona-parent-access-v1/" + mode + "/" + paymentId,
    },
    body: JSON.stringify({ from: mailer.from, to: [address], subject: SUBJECT, text: TEXT, html: BODY }),
    signal: AbortSignal.timeout(7000),
  });
  if (!result.ok) throw new Error("Resend did not accept parent access email");
  const accepted = await result.json() as { id?: unknown };
  if (typeof accepted.id !== "string" || !accepted.id) throw new Error("Parent email receipt unavailable");
  // If this write fails after acceptance, the stable Resend key makes
  // subsequent attempts safe inside the provider window.
  if (await kv(["SET", mailKey, "sent"]) !== "OK") throw new Error("Parent email receipt not saved");
}
