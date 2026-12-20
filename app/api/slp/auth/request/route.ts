import { cleanRef } from "@/lib/referral";
import { NextRequest, NextResponse } from "next/server";
import crypto from "node:crypto";
import {
  kvCmd, kvConfigured, randomToken, hashToken, sendMagicEmail, quickCookie, readSession, liveSession,
  authSecretOk, clinicianRole, clinicianWorkSetting, signFreeDashboardSignup, replaceSlpAccount,
} from "@/lib/slpAuth";
import { contactsConfigured } from "@/lib/contacts";
import { mailConfigured } from "@/lib/mail";
import { safeAttrib, tellCrm } from "@/lib/slpLead";
import { rateLimit } from "@/lib/rateLimit";
import { makeSignInCode, storeSignInCode, reviewEmail } from "@/lib/slpSignIn";
import { sendDashboardInvite } from "@/lib/slpWelcome";
import { linkOrigin } from "@/lib/site";
import { signInOptions, signInPost } from "@/lib/slpSignInOrigin";

export const runtime = "nodejs";

/**
 * FOUNDER HEALTH CHECK — open it in a browser and see whether the sign-up
 * funnel is actually wired in THIS deployment. Presence booleans only, never
 * values, exactly as /api/lead does it.
 *
 * It exists because an ad can be live and spending while a missing
 * environment variable quietly fails every sign-up: the clinician sees a
 * shrug, and nothing in the logs says which rail is down. `ready` is the
 * one number that matters — false means do not spend.
 */
export async function GET() {
  const signing = authSecretOk();
  const store = kvConfigured();
  return NextResponse.json({
    ok: true,
    service: "slp-signup",
    ready: signing && store,
    signing,                                        // SLP_AUTH_SECRET (or non-production)
    store,                                          // KV / Upstash
    email: mailConfigured(),                        // the link can actually be delivered (GoHighLevel, else Resend)
    // The lead reaches an email list: Resend's contacts since 16 Oct 2026
    // (Kit from 24 Sep); the webhook is GoHighLevel's (back on 15 Nov 2026),
    // and either one is enough: deleting LEAD_WEBHOOK_URL must not turn this
    // false while Resend takes every sign-up.
    crm: contactsConfigured() || Boolean(process.env.LEAD_WEBHOOK_URL),
    list: contactsConfigured(),
  });
}

// Constant-time string compare (avoids leaking the admin key via timing).
function safeEqual(a: string, b: string): boolean {
  const ba = Buffer.from(a);
  const bb = Buffer.from(b);
  if (ba.length !== bb.length) return false;
  return crypto.timingSafeEqual(ba, bb);
}

// POST { email, adminKey?, source?, clinicianRole?, workSetting?, flow?, wantCode?, instant? } → email a single-use magic sign-in link.
// flow: undefined (the sign-in page), "trial" or "free-dashboard" (a sign-up form; the same thing now).
// Nobody is signed in here: only opening the emailed link signs in (13 Nov 2026),
// or typing the six-digit code it carries when the sign-in page asked for one
// (`wantCode`, SLPAPP1, 16 Nov 2026: the clinicians' app, where a link opens
// in Safari and can never sign the app in; /api/slp/auth/code takes it).
//
// Admin override: when SLP_ADMIN_KEY is set (>= 8 chars) AND a matching adminKey
// is supplied, the link is returned in the response so the operator can hand it
// to a pilot SLP directly — before Resend/email is configured. Without the key
// the link is only ever emailed; it is never returned to the caller.
/**
 * EVERY EMAIL REACHES THE CRM WHEN IT IS TYPED (Travis, 16 Nov 2026: "I want
 * every email to go to high level"). Since 13 Nov 2026 a new address reached
 * the CRM only once its emailed link was opened, so a clinician who typed
 * their email and never clicked was never a lead. Now the lead goes as soon
 * as the sign-in email is actually sent (a refused send is no lead), still
 * with no account and no authenticated cookie: the inbox is proved, and the account made,
 * by the verify route as before. The address is not proved yet, so it may be
 * a typo or someone else's; that is the cost Travis chose. A mark
 * (`slpcrm:<email>`, a year) tells the verify route the CRM already has it,
 * so opening the link does not send the same lead twice.
 */
async function tellCrmEarly(origin: string, email: string, source: string, attrib: Record<string, string>): Promise<void> {
  try {
    if (typeof (await kvCmd(["GET", "slpcrm:" + email])) === "string") return;
    if (await tellCrm(origin, email, source, "", attrib)) await kvCmd(["SET", "slpcrm:" + email, new Date().toISOString(), "EX", 31536000]);
  } catch { /* never blocks the sign-in email */ }
}

export async function OPTIONS(req: NextRequest) {
  return signInOptions(req);
}

export async function POST(req: NextRequest) {
  return signInPost(req, requestLink);
}

async function requestLink(req: NextRequest) {
  let body: {
    email?: string; adminKey?: string; source?: string; attrib?: unknown;
    clinicianRole?: unknown; workSetting?: unknown; flow?: unknown; wantCode?: unknown; instant?: unknown; ref?: unknown; to?: unknown;
  };
  try {
    body = await req.json();
  } catch {
    return NextResponse.json({ ok: false, error: "Bad request." }, { status: 400 });
  }
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return NextResponse.json({ ok: false, error: "Bad request." }, { status: 400 });
  }
  const email = String(body.email || "").trim().toLowerCase().slice(0, 120);
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    return NextResponse.json({ ok: false, error: "Enter a valid email." }, { status: 400 });
  }
  // Keep accepting old form names from cached pages. The flow carries
  // attribution only. Every link opens the same free dashboard.
  const signupFlow = body.flow === "free-dashboard" || body.flow === "trial" || body.flow === "pro-trial";
  if (body.flow !== undefined && !signupFlow) {
    return NextResponse.json({ ok: false, error: "Bad request." }, { status: 400 });
  }
  // Role and work setting are optional (Travis, 14 Nov 2026: the sign-up form
  // asks for an email only). A caller that sends one must send a real value.
  const role = clinicianRole(body.clinicianRole);
  if (body.clinicianRole !== undefined && !role) {
    return NextResponse.json({ ok: false, error: "Choose SLP or SLPA." }, { status: 400 });
  }
  const workSetting = clinicianWorkSetting(body.workSetting);
  if (body.workSetting !== undefined && workSetting !== "clinic" && workSetting !== "school") {
    return NextResponse.json({ ok: false, error: "Choose Clinic or School." }, { status: 400 });
  }
  if (!kvConfigured()) {
    return NextResponse.json(
      { ok: false, error: "Accounts aren't enabled yet — a data store needs to be connected." },
      { status: 503 },
    );
  }

  /**
   * FAIL BEFORE ANYTHING IS WRITTEN, NOT HALFWAY THROUGH. Without a signing
   * secret, signSession() throws — but by then this route has already stored
   * the account, so the clinician's RETRY takes the "account exists" path and
   * only ever gets an emailed link, which cannot verify either. One missing
   * environment variable would lock a real clinician out permanently and give
   * them a network error to explain it.
   *
   * So the check happens first, above the token, the account and the CRM ping,
   * and says what it is in plain words. GET / on this route reports it too.
   */
  if (!authSecretOk()) {
    return NextResponse.json(
      { ok: false, error: "Sign-in isn't switched on for this deployment yet. Email hello@speaksona.com and we'll get you in." },
      { status: 503 },
    );
  }

  const adminSecret = process.env.SLP_ADMIN_KEY || "";
  const isAdmin =
    adminSecret.length >= 8 &&
    typeof body.adminKey === "string" &&
    safeEqual(body.adminKey, adminSecret);

  const wantCode = body.wantCode === true;
  const instant = body.instant === true;
  if (instant) {
    // On a shared computer a different clinician may have left an account
    // open. Do not send the next person into that dashboard after signup.
    const current = await liveSession(readSession(req));
    if (current && current.email.toLowerCase() !== email) {
      return NextResponse.json({ ok: false, error: "Sign out of the open dashboard first." }, { status: 409 });
    }
  }

  // App Review's account (lib/slpSignIn reviewEmail): nothing is emailed or
  // stored; its fixed code, set in Vercel, is what signs it in.
  if (wantCode && reviewEmail() && email === reviewEmail()) {
    return requested(true, null, true, instant);
  }

  // Every call emails someone, so one address (an IPv6 /64) may ask for at
  // most 20 links an hour, whatever emails it names (audit B2, 13 Nov 2026).
  // An hour at most: the privacy page keeps an IP no longer than that.
  if (!isAdmin) {
    const limited = await rateLimit(req, { key: "slpauth", limit: 20, windowSec: 3600, v6prefix: true });
    if (limited) return limited;
  }

  // Light rate limit: max 5 link requests per email per hour (admins bypass).
  if (!isAdmin) {
    const rl = "slprl:" + email;
    const n = await kvCmd(["INCR", rl]);
    if (n === 1) await kvCmd(["EXPIRE", rl, 3600]);
    if (typeof n === "number" && n > 5) {
      return NextResponse.json({ ok: false, error: "Too many links requested. Try again in an hour." }, { status: 429 });
    }
  }

  const origin = new URL(req.url).origin;
  // The emailed link opens the app's address (APPHOST1, lib/site.ts), so the
  // sign-in cookie lands where the dashboard lives, whichever page asked.
  const linkBase = linkOrigin(origin);

  if (signupFlow) {
    // The emailed token proves the inbox before an account or session exists.
    const token = randomToken();
    const pending = signFreeDashboardSignup({
      email,
      ...(role ? { clinicianRole: role } : {}),
      ...(workSetting === "clinic" || workSetting === "school" ? { workSetting } : {}),
      source: String(body.source || "for-slps").slice(0, 40), attrib: safeAttrib(body.attrib),
      // Share & earn (REFER1): a referral code rides in the signed pending
      // sign-up; only a brand-new account takes it (lib/slpSignIn).
      ...(cleanRef(body.ref) ? { ref: cleanRef(body.ref) } : {}),
    });
    const key = "slptok:" + hashToken(token);
    if (await kvCmd(["SET", key, pending, "EX", 900]) !== "OK") {
      return NextResponse.json({ ok: false, error: "Couldn't make your sign-in link. Try again." }, { status: 503 });
    }
    const link = linkBase + "/api/slp/auth/verify?token=" + encodeURIComponent(token);
    const code = wantCode ? makeSignInCode() : "";
    if (code && !(await storeSignInCode(email, code, pending, key))) {
      await kvCmd(["DEL", key]);
      return NextResponse.json({ ok: false, error: "Couldn't make your sign-in code. Try again." }, { status: 503 });
    }
    const res = await sendDashboardInvite(email, link, code);
    const devLink = isAdmin ? link : res.devLink;
    if (!res.sent && !devLink) await kvCmd(["DEL", key]);
    if (res.sent) await tellCrmEarly(origin, email, String(body.source || "for-slps").slice(0, 40), safeAttrib(body.attrib));
    return requested(res.sent, devLink, code, instant);
  }

  /**
   * EVERY EMAIL PROVES ITS INBOX FIRST (Travis, 13 Nov 2026). Until then a
   * brand-new email was given an account and signed in on the spot, so cold
   * traffic would not leak at the inbox step. But that let anyone sit in a
   * real clinician's future account under her address, with a cookie nothing
   * could take back (audit B3). Now this route only emails the link: no
   * account, no login cookie (the CRM hears of a new address once its email is
   * sent: tellCrmEarly, 16 Nov 2026). The verify route makes the account
   * and ends every session issued
   * before that first inbox-proved sign-in.
   *
   * Nothing here writes an account, so a store that did not answer can no
   * longer overwrite a real one, or its grandfathered missing `terms`.
   */
  const acctKey = "slpacct:" + email;
  let acctRaw: unknown = null;
  try { acctRaw = await kvCmd(["GET", acctKey]); } catch { acctRaw = undefined; }
  let acct: Record<string, unknown> | null = null;
  try { acct = typeof acctRaw === "string" ? JSON.parse(acctRaw) : null; } catch { acct = null; }

  // The greeting is the name the account already holds, never one from this
  // request: a signed-out caller could make Sona email any clinician "Hi
  // <their words>," (audit B2).
  const name = acct ? String(acct.name || "").trim().slice(0, 60) : "";

  // Bind one fixed return destination to the single-use token so the
  // email can be opened on a different device. Never accept a return URL.
  const token = (body.to === "creator" ? "creator_" : "") + randomToken();
  if (await kvCmd(["SET", "slptok:" + hashToken(token), email, "EX", 900]) !== "OK") {
    return NextResponse.json({ ok: false, error: "Couldn't make your sign-in link. Try again." }, { status: 503 });
  }
  const tokKey = "slptok:" + hashToken(token);
  const link = linkBase + "/api/slp/auth/verify?token=" + encodeURIComponent(token);
  const code = wantCode ? makeSignInCode() : "";
  if (code && !(await storeSignInCode(email, code, email, tokKey))) {
    await kvCmd(["DEL", tokKey]);
    return NextResponse.json({ ok: false, error: "Couldn't make your sign-in code. Try again." }, { status: 503 });
  }
  // Show first steps to new clinicians even if they used the sign-in form.
  // If storage didn't answer we can't tell, so send only the sign-in link.
  const res = await sendMagicEmail(email, link, name, { code, signup: !acct && acctRaw === null });

  /**
   * A CLINICIAN THE CRM HAS NEVER HEARD OF. The CRM was once told only when
   * this route created the account, so everyone whose account was made
   * another way — before the CRM was wired on 22 Sep 2026, say — was
   * invisible to GoHighLevel however often they signed in. Travis found it
   * signing up with his own address: the dashboard email arrived, and
   * GoHighLevel never heard of him. (Since 13 Nov 2026 a new account is
   * made, and the CRM told, by the verify route.)
   *
   * So the account carries crmAt once the CRM has taken the lead. Without
   * it, the lead goes on this sign-in, once; with it, never again, because
   * a daily sign-in is not a daily "new signup". The name sent is the one
   * already on the account — this request is not signed in, so it may
   * inform the CRM but never rewrites the account.
   */
  if (!acct && acctRaw === null && res.sent) {
    await tellCrmEarly(origin, email, String(body.source || "slp-signup").slice(0, 40), safeAttrib(body.attrib));
  }
  if (acct && !acct.crmAt && typeof acctRaw === "string") {
    if (await tellCrm(origin, email, String(body.source || "slp-signup").slice(0, 40), name, safeAttrib(body.attrib))) {
      acct.crmAt = new Date().toISOString();
      await replaceSlpAccount(acctKey, acctRaw, acct);
    }
  }
  const devLink = isAdmin ? link : res.devLink;
  return requested(res.sent, devLink, code, instant);
}

// A successful send can offer anonymous games. It cannot sign anyone in,
// and existing native or cached pages that didn't ask get no new cookie.
function requested(sent: boolean, devLink: string | null, code: string | true, instant: boolean) {
  const quick = instant && sent;
  return NextResponse.json({
    ok: true, sent, signedIn: false, devLink,
    ...(code ? { code: true, devCode: devLink ? code : undefined } : {}),
    ...(quick ? { quick: true } : {}),
  }, quick ? { headers: { "Set-Cookie": quickCookie() } } : undefined);
}
