import { NextRequest, NextResponse } from "next/server";
import { kvCmd, kvConfigured, readTicket, signTicket, authSecretOk } from "@/lib/slpAuth";
import { rateLimit } from "@/lib/rateLimit";
import { personalLoginActive } from "@/lib/slpPersonalLogin";
import { covered, StoreUnavailable } from "@/lib/caseload";

/**
 * POST /api/slp/covered { code, ticket } → { ok, covered, ticket? }
 *
 * The family device's question, asked every six hours (Sona.caseRefresh):
 * does the clinician whose link I joined through still cover Premium for me?
 *
 * Every device with a valid ticket from a current clinician is covered,
 * including own-phone tickets. Sharing progress is optional. This read
 * neither shares data nor counts as another signup.
 *
 * Only an AUTHORITATIVE answer is a 200. When the store cannot be read this
 * is a 503, and the device keeps whatever it had: a blip must never read as
 * "your Premium ended".
 *
 * A genuine expired ticket can renew as long as the clinician still has an
 * account. The date alone is ignored. Signature, code, child and own-phone
 * binding are preserved, including on a new 400-day ticket.
 */
export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const NO_STORE = { "Cache-Control": "no-store" };
// The ticket's life, as redeem mints it, and the point past which an answer
// re-issues it. A ticket carries no issue date, so its age is read from what
// is left: fewer than RENEW_DAYS remaining is older than half its life.
const TICKET_DAYS = 400;
const RENEW_DAYS = 200;

function norm(s: string): string {
  return String(s || "").trim().toLowerCase().replace(/[^a-z0-9-]/g, "").slice(0, 40);
}

function unavailable(): NextResponse {
  return NextResponse.json({ ok: false, error: "Couldn't check right now." }, { status: 503, headers: NO_STORE });
}

export async function POST(req: NextRequest) {
  const rl = await rateLimit(req, { key: "slpcovered", limit: 120, windowSec: 3600 });
  if (rl) return rl;
  if (!kvConfigured()) return unavailable();
  // A deployment that cannot verify ANY ticket (production with no
  // SLP_AUTH_SECRET) has nothing to say about this one. Answering 401 would
  // tell every family device its proof is bad; 503 tells it to wait.
  if (!authSecretOk()) return unavailable();

  let body: { code?: unknown; ticket?: unknown };
  try {
    body = await req.json();
  } catch {
    return NextResponse.json({ ok: false, error: "Bad request." }, { status: 400 });
  }
  const code = norm(String(body.code || ""));
  const t = code ? readTicket(String(body.ticket || ""), code, { ignoreExpiry: true, allowPersonal: true }) : null;
  if (!t) return NextResponse.json({ ok: false }, { status: 401, headers: NO_STORE });

  if (t.personal === 1) {
    // Never resolve a personal ID through a caseload, even if the two match.
    try {
      if (!await personalLoginActive(code)) return NextResponse.json({ ok: true, covered: false }, { headers: NO_STORE });
      const renew = t.exp - Date.now() < RENEW_DAYS * 86400000;
      const ticket = renew ? signTicket(t.code, TICKET_DAYS, t.cid || "", { personal: true }) : undefined;
      return NextResponse.json({ ok: true, covered: true, ticket }, { headers: NO_STORE });
    } catch { return unavailable(); }
  }

  const owner = await kvCmd(["GET", "slpcode:" + code]);
  if (owner === undefined) return unavailable();
  // A code nobody owns any more covers nobody — an authoritative no. No new
  // ticket either: there is no clinician left for it to prove anything to.
  if (!owner || typeof owner !== "string") return NextResponse.json({ ok: true, covered: false }, { headers: NO_STORE });

  try {
    if (!await covered(owner)) return NextResponse.json({ ok: true, covered: false }, { headers: NO_STORE });
    // Re-issued only here, after the answer — a 503 or a 401 hands out
    // nothing. Same code, same child binding, same own-phone flag: renewal
    // extends the proof the device already had and never widens it.
    const renew = Number(t.exp) - Date.now() < RENEW_DAYS * 86400000;
    const fresh = renew ? signTicket(t.code, TICKET_DAYS, t.cid || "", { self: t.self === 1 }) : null;
    return NextResponse.json(fresh ? { ok: true, covered: true, ticket: fresh } : { ok: true, covered: true }, { headers: NO_STORE });
  } catch (e) {
    if (e instanceof StoreUnavailable) return unavailable();
    throw e;
  }
}
