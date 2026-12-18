import { kvCmd } from "@/lib/slpAuth";
import { covered } from "@/lib/caseload";

/**
 * Both the therapist link and family login count successful signups per
 * code and owner over the same 400-day window. Every current clinician
 * account is uncapped. As in /api/slp/redeem, the fallback cap applies
 * only if the account cannot be confirmed.
 */
export const REDEEM_CAP = 60;
export const SIGNUP_WINDOW_S = 60 * 60 * 24 * 400; // ~annual, as long as a ticket lives

// The words a parent reads at the cap of a login. As at the link's cap, never
// "ask for a new one": the cap counts the clinician, so a new login from the
// same clinician hits the same wall, and only Sona can look at why.
export const CAPPED_LOGIN_ERROR = "Your speech therapist's sign-ups have reached their limit — ask them to contact Sona.";

type Kv = (cmd: (string | number)[]) => Promise<unknown>;

/**
 * Count one successful sign-up for `code` (lowercase) owned by `owner`.
 * True when it is past the cap and must be refused.
 */
export async function countSignup(code: string, owner: string, kv: Kv = kvCmd): Promise<boolean> {
  let isCovered = false;
  try { isCovered = await covered(String(owner), { kv }); } catch { isCovered = false; }
  const cap = isCovered ? Infinity : REDEEM_CAP;
  const capKey = "slpredeem:" + String(code).toLowerCase();
  const n = await kv(["INCR", capKey]);
  if (typeof n === "number") {
    if (n === 1) await kv(["EXPIRE", capKey, SIGNUP_WINDOW_S]);
    if (n > cap) return true;
  }
  const ownerKey = "slpredeem-owner:" + String(owner).trim().toLowerCase();
  const m = await kv(["INCR", ownerKey]);
  if (typeof m === "number") {
    if (m === 1) await kv(["EXPIRE", ownerKey, SIGNUP_WINDOW_S]);
    if (m > cap) return true;
  }
  return false;
}
