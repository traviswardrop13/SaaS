import { kvCmd, liveSession, readSession } from "@/lib/slpAuth";
import { foreignOrigin } from "@/lib/origin";

export const membersKey = "creator:members";
export const approvalKey = (email: string) => "creator:approved:" + email;
export const removedKey = (email: string) => "creator:removed:" + email;

// A creator needs a signed-in, verified clinician account on web or in the
// clinicians' app. There's no plan or caseload requirement. Unlike a legacy
// roster read, a missing verification marker must fail closed for earnings.
export async function creatorSession(req: Request) {
  if (foreignOrigin(req)) return null;
  const s = await liveSession(readSession(req));
  if (!s?.iat || !s.exp) return null;
  const email = s.email.trim().toLowerCase();
  const values = await kvCmd(["MGET", "slpsessfrom:" + email, "slpacct:" + email, approvalKey(email), removedKey(email)]);
  if (!Array.isArray(values) || values.length !== 4) throw new Error("Creator access unavailable");
  const [from, account, approval, revoked] = values;
  if (!(Number(from) > 0 && s.iat >= Number(from)) || typeof account !== "string" || !account) return null;
  const removed = revoked !== null;
  const approvedAt = !removed && typeof approval === "string" && Number.isFinite(Date.parse(approval)) ? approval : null;
  return { email, approved: !!approvedAt, approvedAt, removed, issuedAt: s.iat };
}
