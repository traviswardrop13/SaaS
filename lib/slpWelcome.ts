import { createHash } from "node:crypto";
import { kvCmd, sendMagicEmail } from "@/lib/slpAuth";
import { contactSuppressed } from "@/lib/contacts";
import { config, DAY_MS, esc, unsubToken } from "@/lib/nurture";
import { sendMail } from "@/lib/mail";
import { APP_ORIGIN } from "@/lib/site";

// This queue is separate from family tips. Only successful new dashboard
// requests can send the first message. Only a verified new account can
// schedule the remaining two. No lead import or public role field enrolls.
const DUE = "slpwelcome:due";
const id = (email: string) => createHash("sha256").update("slp-welcome:" + email).digest("hex");
const startKey = (email: string) => "slpwelcome:start:" + id(email);
const verifiedKey = (email: string) => "slpwelcome:verified:" + id(email);
type Login = { link: string; code: string };
type Followup = 2 | 4;

function message(step: Login | Followup) {
  if (step === 2) return {
    subject: "Send Sona to your first family in 1 minute",
    paragraphs: [
      "Hi there,",
      "Open your dashboard and choose Add a family. If prompted, finish your profile and choose a short code for your family links.",
      "Enter the parent’s email, pick a target sound and choose Create login and email it.",
      "Prefer to send the login yourself? Leave the email blank, choose Create login and copy the message.",
      "Once the family shares progress, you can see which days they practiced at home.",
    ],
    button: "Open my dashboard", url: APP_ORIGIN + "/slps",
  };
  if (step === 4) return {
    subject: "Get paid to post about Sona",
    paragraphs: [
      "Hi there,",
      "You can get paid to make short videos about Sona.",
      "Choose Creator Program under Caseload in your dashboard. Tap Apply and use your Sona email on the form. Once we approve your application, you’ll find your Creator Hub in the same spot.",
    ],
    button: "Open Creator Program", url: APP_ORIGIN + "/slps#creator",
  };
  return {
    subject: "Your free Sona dashboard is ready",
    paragraphs: [
      "Hi there,",
      "Free for you and every family you work with.",
      "Open your dashboard below or enter this six-digit code on the sign-in screen.",
      step.code.slice(0, 3) + " " + step.code.slice(3),
      "Your code and link expire in 15 minutes. If you didn’t request this email, you can ignore it.",
    ],
    button: "Open my dashboard", url: step.link,
  };
}

async function deliver(email: string, step: Login | Followup, cfg: NonNullable<ReturnType<typeof config>>) {
  const { subject, paragraphs, button, url } = message(step);
  const unsub = `${APP_ORIGIN}/api/email/unsub?e=${encodeURIComponent(email)}&k=${unsubToken(email, cfg.secret)}`;
  const sign = "Rachel, MS, CF-SLP\nSona co-founder";
  const text = [...paragraphs, button + "\n" + url, sign, "Sona · " + cfg.postal + "\nUnsubscribe\n" + unsub].join("\n\n");
  const html = `<div style="margin:auto;max-width:540px;font:16px/1.5 system-ui,sans-serif;color:#17384a">` +
    paragraphs.map(p => /^\d{3} \d{3}$/.test(p) ? `<p style="font-size:27px;font-weight:700">${p}</p>` : `<p>${esc(p)}</p>`).join("") +
    `<p><a href="${esc(url)}" style="display:inline-block;padding:12px 18px;background:#006e64;color:white;border-radius:12px;text-decoration:none;font-weight:700">${esc(button)}</a></p>` +
    `<p>${sign.replace("\n","<br>")}</p><p style="font-size:13px">Sona · ${esc(cfg.postal)}<br><a href="${unsub}">Unsubscribe</a></p></div>`;
  return sendMail({
    from: cfg.from, replyTo: cfg.replyTo, to: email, subject, text, html,
    idempotencyKey: `slp-welcome-${typeof step === "number" ? step : 0}-${id(email)}`,
    headers: { "List-Unsubscribe": `<${unsub}>`, "List-Unsubscribe-Post": "List-Unsubscribe=One-Click" },
  }, { channel: "resend", retry429Ms: 1100 });
}

// A returning or unsubscribed clinician can always request a transactional
// sign-in. Suppression or missing marketing config must never lock them out.
export async function sendDashboardInvite(email: string, link: string, code: string) {
  const loginOnly = () => sendMagicEmail(email, link, "", { code });
  const cfg = config();
  if (!cfg?.key || !code || await kvCmd(["GET", "slpacct:" + email]) !== null) return loginOnly();
  if (await contactSuppressed(email) !== false) return loginOnly();
  const key = startKey(email);
  // A lifetime deduplication mark holds only the sign-up timestamp. A
  // second request gets a normal code, even before the first link is opened.
  if (await kvCmd(["SET", key, String(Date.now()), "NX"]) !== "OK") return loginOnly();
  const result = await deliver(email, { link, code }, cfg);
  // A definite rejection can be retried. A network timeout may have sent it.
  if (!result.ok && result.status > 0) await kvCmd(["DEL", key]);
  return { sent: result.ok, devLink: null };
}

export async function scheduleSlpWelcome(email: string) {
  // A new code can complete an old pending signup. Count days from
  // verification, but never enroll a deleted and recreated address twice.
  if (!(Number(await kvCmd(["GET", startKey(email)])) > 0)) return;
  const now = Date.now();
  if (await kvCmd(["SET", verifiedKey(email), String(now), "NX"]) === "OK") {
    await kvCmd(["ZADD", DUE, now + 2 * DAY_MS, "2:" + email]);
  }
}

export async function runSlpWelcome(now = Date.now(), deadline = Infinity) {
  const cfg = config();
  if (!cfg?.key) return { sent: 0 };
  const due = await kvCmd(["ZRANGEBYSCORE", DUE, "-inf", now, "LIMIT", 0, 100]);
  let sent = 0;
  if (!Array.isArray(due)) return { sent };
  for (const entry of due) {
    if (Date.now() >= deadline) break;
    // Day-specific queue members prevent an old worker taking a new step.
    if (typeof entry !== "string" || await kvCmd(["ZREM", DUE, entry]) !== 1) continue;
    const match = /^([24]):([^@\s]+@[^@\s]+\.[^@\s]+)$/.exec(entry);
    if (!match) continue;
    const day = Number(match[1]) as Followup, email = match[2];
    const account = await kvCmd(["GET", "slpacct:" + email]);
    if (account === null) continue;
    const off = await contactSuppressed(email);
    if (off) continue;
    const start = await kvCmd(["GET", verifiedKey(email)]);
    if (off === null || account === undefined || start === undefined) {
      await kvCmd(["ZADD", DUE, now + DAY_MS, entry]);
      continue;
    }
    if (!(Number(start) > 0)) continue;
    const result = await deliver(email, day, cfg);
    if (!result.ok) {
      if (result.status === 429 || result.status >= 500) await kvCmd(["ZADD", DUE, now + DAY_MS, entry]);
      continue;
    }
    sent++;
    if (day === 2) {
      await kvCmd(["ZADD", DUE, Math.max(Number(start) + 4 * DAY_MS, now + DAY_MS), "4:" + email]);
    }
  }
  return { sent };
}
