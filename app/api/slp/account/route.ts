import { NextRequest, NextResponse } from "next/server";
import crypto from "node:crypto";
import { kvCmd, readSession, liveSession, signSession, sessionCookie, SESSION_MAX_AGE, makeFamilyKey, replaceSlpAccount, clearCookie, kvConfigured } from "@/lib/slpAuth";
import { FREE_THERAPIST_TERMS } from "@/lib/caseload";
import { deleteClinicianAccount } from "@/lib/slpDelete";
import { rateLimit } from "@/lib/rateLimit";
import { foreignOrigin } from "@/lib/origin";

const SUFFIX = "abcdefghjkmnpqrstuvwxyz23456789";
function suffix(n: number): string { let o = ""; const b = crypto.getRandomValues(new Uint8Array(n)); for (let i = 0; i < n; i++) o += SUFFIX[b[i] % SUFFIX.length]; return o; }

export const runtime = "nodejs";

function slug(s: string): string {
  return s.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 40);
}

function accountSaveFailure(conflict: boolean): NextResponse {
  return NextResponse.json({
    ok: false, error: conflict ? "Your account changed while you were saving. Try again." : "Couldn't save your account just now. Try again in a moment.",
  }, { status: conflict ? 409 : 503 });
}

// Hide the Today invitation for this clinician on all their devices. An old
// tab must not edit a different account, claim a code or restore a deleted one.
export async function PATCH(req: NextRequest) {
  const s = await liveSession(readSession(req));
  if (!s) return NextResponse.json({ ok: false }, { status: 401 });
  if (foreignOrigin(req)) return NextResponse.json({ ok: false }, { status: 403 });
  const body = await req.json().catch(() => null);
  if (body?.hideCreatorCard !== true || typeof body.code !== "string" || !body.code) {
    return NextResponse.json({ ok: false }, { status: 400 });
  }
  const key = "slpacct:" + s.email;
  const raw = await kvCmd(["GET", key]);
  if (typeof raw !== "string") return accountSaveFailure(raw === null);
  let account: Record<string, unknown>;
  try { account = JSON.parse(raw); } catch { return accountSaveFailure(false); }
  if (account?.code !== body.code) return accountSaveFailure(true);
  if (account.creatorCardHidden !== true) {
    const saved = await replaceSlpAccount(key, raw, { ...account, creatorCardHidden: true });
    if (saved !== "OK") return accountSaveFailure(saved === null);
  }
  return NextResponse.json({ ok: true, creatorCardHidden: true });
}

// POST { name, clinic, code } → save the signed-in SLP's profile + claim their code.
export async function POST(req: NextRequest) {
  const s = await liveSession(readSession(req));
  if (!s) return NextResponse.json({ ok: false, error: "Not signed in." }, { status: 401 });

  let body: { name?: string; clinic?: string; code?: string; rotateKey?: boolean; ensureFamilyKey?: boolean };
  try {
    body = await req.json();
  } catch {
    return NextResponse.json({ ok: false, error: "Bad request." }, { status: 400 });
  }

  const onlyFamilyKey = body?.ensureFamilyKey === true;
  if (onlyFamilyKey && foreignOrigin(req)) {
    return NextResponse.json({ ok: false, error: "Open this from your dashboard." }, { status: 403 });
  }

  const acctKey = "slpacct:" + s.email;
  let acct: Record<string, unknown> = {};
  let raw: unknown = null;
  try {
    raw = await kvCmd(["GET", acctKey]);
    if (raw) acct = JSON.parse(String(raw));
  } catch {
    acct = {};
  }
  // This route rewrites the account WHOLE, so a read that failed must not
  // become a write: the clinician's code, family key and — since 24 Sep 2026
  // — whether they are grandfathered (no `terms` field) would all be
  // replaced by a blank. The store said nothing; neither do we.
  if (raw !== null && typeof raw !== "string") {
    return NextResponse.json({ ok: false, error: "Couldn't reach your account just now — try again in a moment." }, { status: 503 });
  }
  // Preparing a link can repair an existing account, including a legacy
  // one that has a code but no key. It cannot recreate a deleted account,
  // save profile fields or rotate a key.
  if (onlyFamilyKey) {
    if (typeof acct?.code !== "string" || !acct.code) {
      return NextResponse.json({ ok: false, error: "Finish setting up your account first." }, { status: 409 });
    }
    if (typeof acct.familyKey !== "string" || !acct.familyKey) {
      acct.familyKey = makeFamilyKey();
      const saved = await replaceSlpAccount(acctKey, raw, acct);
      if (saved !== "OK") return accountSaveFailure(saved === null);
    }
    return NextResponse.json({ ok: true, code: acct.code, familyKey: acct.familyKey }, { headers: { "Cache-Control": "no-store" } });
  }

  // Stamp a new account only. Existing accounts keep their original terms.
  if (raw === null) acct.terms = FREE_THERAPIST_TERMS;
  acct.email = s.email;
  if (typeof body.name === "string") acct.name = body.name.slice(0, 80);
  if (typeof body.clinic === "string") acct.clinic = body.clinic.slice(0, 80);

  if (typeof body.code === "string" && body.code.trim()) {
    const c = slug(body.code);
    if (!c) return NextResponse.json({ ok: false, error: "Pick a valid code." }, { status: 400 });
    // Codes must be unique across SLPs (they key the family roster). Claim
    // atomically with SET NX so two SLPs can't win the same unclaimed code in a
    // race (the old GET-then-SET was last-write-wins). NX no-ops if it exists,
    // so re-confirm ownership afterward.
    await kvCmd(["SET", "slpcode:" + c, s.email, "NX"]);
    const owner = await kvCmd(["GET", "slpcode:" + c]);
    if (owner && String(owner) !== s.email) {
      return NextResponse.json({ ok: false, error: "That code is taken — try another." }, { status: 409 });
    }
    acct.code = c;
  }
  // AUTO-MINT: an authenticated SLP with no code yet gets one derived from
  // their email (readable on a handout: "rachel-k4"), claimed atomically. This
  // is the ONLY place a credential is created now — the caller is proven by the
  // session cookie, which is why the old unauthenticated /api/slp/register
  // (an open credential-minting oracle) was deleted.
  if (!acct.code) {
    const stem = slug(String(s.email).split("@")[0]) || "slp";
    for (let attempt = 0; attempt < 6 && !acct.code; attempt++) {
      const cand = (stem + "-" + suffix(2 + Math.floor(attempt / 2))).slice(0, 30);
      await kvCmd(["SET", "slpcode:" + cand, s.email, "NX"]);
      const own = await kvCmd(["GET", "slpcode:" + cand]);
      if (own && String(own) === s.email) acct.code = cand;
    }
  }
  // ROTATE: a fresh family key on request, minted by the one function that
  // mints them. What it does and does not do — a clinician should know both
  // before they tap it:
  //   - every link and handout carrying the OLD key stops redeeming at once —
  //     the caseload link and every per-child invite alike — which is the
  //     point (a link that got forwarded too far dies here);
  //   - families ALREADY enrolled keep syncing, because /api/pilot and
  //     /api/homework trust the enrolment ticket their device was handed at
  //     redeem time, not the key. Rotating never knocks a real child off the
  //     dashboard; it only closes the door to new redemptions on the old link.
  if (body.rotateKey === true && acct.code) acct.familyKey = makeFamilyKey();
  // every account with a code carries a family key — the "password" half of
  // the credential that unlocks Sona free for that SLP's families
  if (acct.code && !acct.familyKey) acct.familyKey = makeFamilyKey();
  if (!acct.createdAt) acct.createdAt = new Date().toISOString();
  const saved = await replaceSlpAccount(acctKey, raw, acct);
  if (saved !== "OK") return accountSaveFailure(saved === null);

  // Refresh the session so it carries the (possibly new) code.
  const session = signSession({
    email: s.email,
    code: (acct.code as string) || "",
    iat: Date.now(),
    exp: Date.now() + SESSION_MAX_AGE * 1000,
  });
  // `email` too (24 Sep 2026), as GET and /api/slp/auth/me already say it:
  // the dashboard replaces its account with this answer after every save,
  // and the own-phone card names the inbox the link goes to — without it,
  // "your account email" was all a clinician could read.
  const res = NextResponse.json({
    ok: true,
    email: s.email,
    code: (acct.code as string) || "",
    familyKey: (acct.familyKey as string) || "",
    name: (acct.name as string) || "",
    clinic: (acct.clinic as string) || "",
  });
  res.headers.set("Set-Cookie", sessionCookie(session, SESSION_MAX_AGE));
  return res;
}

// GET → the signed-in SLP's credential (auto-minting on first read via the same
// path as POST would, but read-only friendly). Used by Settings + the dashboard.
export async function GET(req: NextRequest) {
  const s = await liveSession(readSession(req));
  if (!s) return NextResponse.json({ ok: false, error: "Not signed in." }, { status: 401 });
  const acctKey = "slpacct:" + s.email;
  let acct: Record<string, unknown> = {};
  try { const raw = await kvCmd(["GET", acctKey]); if (raw) acct = JSON.parse(String(raw)); } catch { acct = {}; }
  return NextResponse.json({
    ok: true,
    email: s.email,
    code: (acct.code as string) || "",
    familyKey: (acct.familyKey as string) || "",
    name: (acct.name as string) || "",
    clinic: (acct.clinic as string) || "",
  });
}

/**
 * DELETE { confirm: "<the account's email>" } → delete this clinician's
 * account and everything Sona holds for it (lib/slpDelete). Signed in, from
 * the dashboard's own page, with the email typed back as the confirmation.
 * Refused while a paid plan still renews: cancel it first, so no card is
 * charged for an account that is gone (SLPAPP1, 16 Nov 2026).
 */
export async function DELETE(req: NextRequest) {
  const s = await liveSession(readSession(req));
  if (!s) return NextResponse.json({ ok: false, error: "Not signed in." }, { status: 401 });
  const origin = req.headers.get("origin");
  if (origin && origin !== new URL(req.url).origin) return NextResponse.json({ ok: false, error: "Delete your account from your Sona dashboard." }, { status: 403 });
  const limited = await rateLimit(req, { key: "slpdelete", limit: 10, windowSec: 3600 });
  if (limited) return limited;
  let body: { confirm?: unknown };
  try { body = await req.json(); } catch { body = {}; }
  const typed = String((body && body.confirm) || "").trim().toLowerCase();
  if (typed !== s.email.toLowerCase()) {
    return NextResponse.json({ ok: false, error: "Type your account's email to confirm." }, { status: 400 });
  }
  if (!kvConfigured()) return NextResponse.json({ ok: false, error: "Accounts aren't enabled here." }, { status: 503 });
  const r = await deleteClinicianAccount(s.email);
  if (!r.ok) {
    if (r.why === "renews") {
      return NextResponse.json({
        ok: false, renews: true,
        error: "An existing subscription still renews. Contact hello@speaksona.com to cancel it before deleting this account.",
      }, { status: 409 });
    }
    return NextResponse.json({ ok: false, error: "We couldn't finish deleting your account. Try again in a moment." }, { status: 503 });
  }
  const res = NextResponse.json({ ok: true, deleted: true });
  res.headers.set("Set-Cookie", clearCookie());
  return res;
}
