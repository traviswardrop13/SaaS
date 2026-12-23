import { NextRequest, NextResponse } from "next/server";
import { kvCmd } from "@/lib/slpAuth";
import { cleanEmail, isLifetimeGrant, parentLifeKey } from "@/lib/stripePurchase";
import { parentTokKey } from "@/lib/parentWelcome";

/**
 * THE LINK IN THE PARENT'S WELCOME EMAIL (10 Dec 2026).
 *
 * GET spends nothing. A mail scanner that opens every link must not use up
 * the only sign-in, the same rule as the clinician's link. POST is the
 * button on that page: it uses the token once and turns Sona on in THIS
 * browser (sona.sub.v1, the same record Settings → Restore writes).
 *
 * The iPhone and iPad app does not share that browser's storage. The page
 * says so, and names the email to type under Settings → Restore. The grant
 * itself was written when Stripe said the payment succeeded, so Restore
 * works after this link has expired.
 */
export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const esc = (s: string) => s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);

function html(body: string): NextResponse {
  return new NextResponse(
    `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>Your Sona access</title>` +
    `<body style="margin:0;background:#f4f8fc;font-family:-apple-system,'Segoe UI',Roboto,sans-serif;display:flex;align-items:center;justify-content:center;min-height:100vh;">` +
    `<main style="background:#fff;border-radius:20px;padding:32px 26px;max-width:440px;margin:20px;box-shadow:0 6px 24px rgba(22,56,79,.08);">` +
    `<img src="/assets/brand/echo-logo.webp" width="64" height="64" alt="" style="display:block;margin:0 auto 12px;">` +
    body +
    `</main></body></html>`,
    {
      headers: {
        "content-type": "text/html; charset=utf-8",
        "cache-control": "no-store",
        "x-robots-tag": "noindex",
        "referrer-policy": "same-origin",
      },
    },
  );
}

function usedUp(): NextResponse {
  return html(
    `<h1 style="margin:0;font-size:21px;font-weight:800;color:#16384f;text-align:center;">This link has expired</h1>` +
    `<p style="margin:12px 0 0;font-size:15px;line-height:1.6;color:#46627a;">Your payment still stands. On an iPhone or iPad, open the Sona app, go to Settings, tap Restore, and enter the email you paid with. Then tap Restore access.</p>`,
  );
}

function ready(email: string, token: string): NextResponse {
  const action = "/api/family/welcome?token=" + encodeURIComponent(token);
  return html(
    `<h1 style="margin:0;font-size:21px;font-weight:800;color:#16384f;text-align:center;">Sona is ready</h1>` +
    `<p style="margin:12px 0 0;font-size:15px;line-height:1.6;color:#46627a;">Lifetime access is on for <b>${esc(email)}</b>.</p>` +
    `<p style="margin:12px 0 0;font-size:15px;line-height:1.6;color:#46627a;"><b>On an iPhone or iPad,</b> open the Sona app, go to Settings, tap Restore, enter ${esc(email)}, and tap Restore access. The app keeps its own sign-in.</p>` +
    `<form method="post" action="${esc(action)}" style="margin:20px 0 0;text-align:center;"><button type="submit" style="border:none;border-radius:14px;background:#0e9c99;color:#fff;font-weight:800;font-size:16px;padding:14px 30px;cursor:pointer;">Open Sona in this browser</button></form>`,
  );
}

function opened(email: string): NextResponse {
  const quoted = JSON.stringify(email);
  return html(
    `<h1 style="margin:0;font-size:21px;font-weight:800;color:#16384f;text-align:center;">Sona is on in this browser</h1>` +
    `<p style="margin:12px 0 0;font-size:15px;line-height:1.6;color:#46627a;">Lifetime access is on for <b>${esc(email)}</b>.</p>` +
    `<p style="margin:12px 0 0;font-size:15px;line-height:1.6;color:#46627a;"><b>On an iPhone or iPad,</b> open the Sona app, go to Settings, tap Restore, enter ${esc(email)}, and tap Restore access.</p>` +
    `<p style="margin:20px 0 0;text-align:center;"><a href="/today.html" style="display:inline-block;background:#0e9c99;color:#fff;font-weight:800;text-decoration:none;padding:14px 30px;border-radius:14px;">Continue</a></p>` +
    `<script>try{localStorage.setItem("sona.sub.v1",JSON.stringify({active:true,email:${quoted},source:"stripe",since:Date.now(),checked:Date.now()}));}catch(e){}</script>`,
  );
}

async function emailFor(token: string): Promise<string | undefined> {
  if (!token) return "";
  let raw: unknown;
  try { raw = await kvCmd(["GET", parentTokKey(token)]); } catch { return undefined; }
  if (raw === undefined) return undefined;
  return cleanEmail(raw);
}

export async function GET(req: NextRequest) {
  const token = new URL(req.url).searchParams.get("token") || "";
  const email = await emailFor(token);
  if (email === undefined) return usedUp();
  if (!email) return usedUp();
  return ready(email, token);
}

export async function POST(req: NextRequest) {
  const url = new URL(req.url);
  const origin = req.headers.get("origin");
  if (origin && origin !== url.origin) return usedUp();
  const token = url.searchParams.get("token") || "";
  if (!token) return usedUp();
  const raw = await kvCmd(["GETDEL", parentTokKey(token)]);
  if (raw === undefined || !cleanEmail(raw)) return usedUp();
  const email = cleanEmail(raw);
  const grant = await kvCmd(["GET", parentLifeKey(email)]);
  if (grant === undefined || !isLifetimeGrant(grant)) return usedUp();
  return opened(email);
}
