import { kvCmd, liveSession, readSession } from "@/lib/slpAuth";
import { slpAppRequest } from "@/lib/slpApp";
import { foreignOrigin } from "@/lib/origin";

export const APPLICANTS = "creator:applicants";
export const approvalKey = (email: string) => "creator:approved:" + email.trim().toLowerCase();

/**
 * The creator program is independent of Sona Pro. It never opens a caseload.
 * Check the caller's own signed session and the founder grant on every read
 * and write, including requests for the scripts and hooks.
 */
export async function creatorSession(req: Request): Promise<{ email: string; approved: boolean } | null> {
  if (slpAppRequest(req.headers.get("user-agent")) || foreignOrigin(req)) return null;
  let session;
  try { session = await liveSession(readSession(req)); } catch { return null; }
  if (!session?.iat || !session.exp) return null;
  const email = session.email.trim().toLowerCase();
  // liveSession deliberately tolerates a missing marker on legacy accounts.
  // For earnings, require a proved inbox and a live account even on a KV blip.
  const state = await kvCmd(["MGET", "slpsessfrom:" + email, "slpacct:" + email, approvalKey(email)]);
  if (!Array.isArray(state) || state.length !== 3) throw new Error("Creator access unavailable");
  const since = Number(state[0]);
  if (!(since > 0 && session.iat >= since) || typeof state[1] !== "string" || !state[1]) return null;
  return { email, approved: state[2] === "1" };
}
