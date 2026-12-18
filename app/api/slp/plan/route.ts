import { NextRequest, NextResponse } from "next/server";
import { readSession, liveSession, kvConfigured, kvCmd } from "@/lib/slpAuth";
import { tellCrm } from "@/lib/slpLead";
import { rateLimit } from "@/lib/rateLimit";
import {
  activateFromSession, clinicStatus, grandfathered, readAcct, readPlan, recordActive, StoreUnavailable,
} from "@/lib/caseload";
import { retiredCheckout } from "@/lib/therapistAccess";

// Existing receipts can still be reconciled. They never determine whether
// this clinician can open their dashboard or invite a family.
export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const SESSION_ID = /^cs_[A-Za-z0-9_]{10,240}$/;
const NO_STORE = { "Cache-Control": "no-store" };

function storeDown(): NextResponse {
  return NextResponse.json({ ok: false, error: "Couldn't load your account just now — try again in a moment." }, { status: 503, headers: NO_STORE });
}

export async function GET(req: NextRequest) {
  const s = await liveSession(readSession(req));
  if (!s) return NextResponse.json({ ok: false, error: "sign in required" }, { status: 401 });
  const rl = await rateLimit(req, { key: "slpplan-read", limit: 120, windowSec: 3600 });
  if (rl) return rl;
  if (!kvConfigured()) return NextResponse.json({ ok: false, error: "no data store connected" }, { status: 503 });

  // The success redirect. Stored only if Stripe vouches for it (lib/caseload
  // activateFromSession); a refused or unreadable session stores nothing
  // and the answer below is simply what was already true.
  //
  // RETRYABLE (24 Sep 2026). Asking again with the same id is always safe —
  // activation stores the same mirror twice — and when Stripe could not be
  // READ (a blip, not a refusal) the answer says `retry: true`, so the
  // dashboard keeps the id and "Check again" asks Stripe about this session
  // directly instead of waiting on the search index. A refusal (another
  // clinician's session, a family's, an unfinished one) never says retry.
  const sid = (new URL(req.url).searchParams.get("session") || "").trim();
  let activated: boolean | undefined;
  let activatedPlan: string | undefined;
  let retry = false;
  if (sid) {
    activated = false;
    if (SESSION_ID.test(sid)) {
      try {
        const got = await activateFromSession(s.email, sid);
        activated = got.activated;
        if (got.activated) activatedPlan = got.kind;
        // TELL GOHIGHLEVEL ABOUT A NEW SONA PRO (Travis, 17 Nov 2026: trials
        // and new customers into the CRM). Once per subscription (SET NX), so
        // a reload or "Check again" never sends it twice; awaited with
        // tellCrm's own fuse, and a CRM hiccup never changes this answer.
        if (got.activated && got.kind === "pro" && got.subId) {
          const plan = got.status === "trialing" ? "trial" : "paid";
          const first = await kvCmd(["SET", "slpcrm-pro:" + got.subId, plan, "NX", "EX", 31536000]).catch(() => null);
          if (first === "OK") await tellCrm(new URL(req.url).origin, s.email, "sona-pro", "", {}, plan);
        }
      } catch (e) {
        retry = true;
        console.error("[slp plan] could not read the checkout session:", e instanceof Error ? e.message : String(e));
      }
    }
  }

  try {
    const acct = await readAcct(s.email);
    if (!acct) return NextResponse.json({ ok: false, error: "sign in required" }, { status: 401, headers: NO_STORE });
    // Preserve clinic roles for existing teams. No new Pro or Clinic sales.
    const [pro, clinic] = await Promise.all([readPlan(s.email, kvCmd, "pro"), clinicStatus(s.email)]);
    let who: { ownerName?: string; practiceName?: string } = {};
    if (clinic.role === "member") {
      const o = await readAcct(clinic.owner);
      who = { ownerName: String((o && o.name) || "").slice(0, 80), practiceName: String((o && o.clinic) || "").slice(0, 80) };
    }
    return NextResponse.json({
      ok: true,
      active: true,
      source: "free",
      self: { active: true, eligible: true, source: "free" },
      pro: { active: recordActive(pro), offer: false },
      clinic: { on: false, offer: false, role: clinic.role, active: clinic.active, ...who },
      dashboard: { open: true },
      grandfathered: grandfathered(acct),
      ...(sid ? { activated } : {}),
      ...(activatedPlan ? { activatedPlan } : {}),
      ...(retry ? { retry: true } : {}),
    }, { headers: NO_STORE });
  } catch (e) {
    if (e instanceof StoreUnavailable) return storeDown();
    throw e;
  }
}

export async function POST(req: NextRequest) {
  return retiredCheckout(req);
}
