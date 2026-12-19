import crypto from "node:crypto";
import { kvCmd, type Session } from "@/lib/slpAuth";
import {
  cleanUsername, failKey, hashPassword, loginKey, makePassword, makeUsername,
  type Kv, type LoginRecord,
} from "@/lib/familyLogin";

// A personal app login belongs to the clinician even before profile setup.
// It has no family, invite, caseload code or child. The app can use its
// existing login screen and password handling, but the ticket it receives
// must never be usable to enroll a child or read an assignment.
const byOwner = (email: string) => "slppersonal:" + email;
const byCode = (code: string) => "slppersonalcode:" + code;
const codePattern = /^sp[a-f0-9]{20}$/;

async function get(key: string, kv: Kv): Promise<string | null> {
  const value = await kv(["GET", key]);
  if (value === null || typeof value === "string") return value;
  throw new Error("Personal login store unavailable");
}

function ownsAccount(raw: string | null, email: string): boolean {
  if (!raw) return false;
  const account = JSON.parse(raw);
  return !!account && typeof account === "object" && !Array.isArray(account) &&
    typeof account.email === "string" && account.email.toLowerCase() === email;
}

function record(raw: string | null, user: string): LoginRecord | null {
  if (!raw) return null;
  const r = JSON.parse(raw) as LoginRecord;
  return r && r.v === 1 && r.personal === true && r.user === user && r.owner &&
    !r.inv && !r.cid && codePattern.test(r.code) ? r : null;
}

// Outages throw. Only a definite no may turn off access on a device.
export async function personalLoginActive(code: string, user?: string, kv: Kv = kvCmd): Promise<boolean> {
  if (!codePattern.test(code)) return false;
  const indexed = await get(byCode(code), kv);
  if (!indexed || cleanUsername(indexed) !== indexed || (user !== undefined && user !== indexed)) return false;
  const r = record(await get(loginKey(indexed), kv), indexed);
  if (!r || r.code !== code) return false;
  const [account, ownerLogin] = await Promise.all([get("slpacct:" + r.owner, kv), get(byOwner(r.owner), kv)]);
  return ownerLogin === indexed && ownsAccount(account, r.owner);
}

// Only an inbox-verified session may set a password. The first verified
// sign-in records a cutoff, unlike legacy sessions issued on email alone.
// Recheck it atomically with the writes, including when liveSession could
// not read the store. A racing dashboard never learns another tab's secret.
const SAVE = `-- slppersonal:save
if redis.call('GET', KEYS[1]) ~= ARGV[1] then return 0 end
local cutoff = tonumber(redis.call('GET', KEYS[6]) or '0')
if not cutoff or cutoff <= 0 or cutoff > tonumber(ARGV[5]) then return -1 end
if ARGV[3] == '' then
  if redis.call('GET', KEYS[2]) then return 0 end
  if redis.call('EXISTS', KEYS[3]) == 1 or redis.call('EXISTS', KEYS[4]) == 1 then return 2 end
else
  if redis.call('GET', KEYS[2]) ~= ARGV[2] or redis.call('GET', KEYS[3]) ~= ARGV[3]
    or redis.call('GET', KEYS[4]) ~= ARGV[2] then return 0 end
end
redis.call('SET', KEYS[2], ARGV[2])
redis.call('SET', KEYS[3], ARGV[4])
redis.call('SET', KEYS[4], ARGV[2])
redis.call('DEL', KEYS[5])
return 1`;

type LoginResult = { ok: true; user: string; password?: string } | { ok: false; status: 401 | 409 };
const stale = { ok: false, status: 409 } as const;

export async function ensurePersonalLogin(session: Session, resetUser?: string, kv: Kv = kvCmd): Promise<LoginResult> {
  const email = session.email.toLowerCase();
  const accountKey = "slpacct:" + email;
  const [account, current] = await Promise.all([get(accountKey, kv), get(byOwner(email), kv)]);
  if (!account || !ownsAccount(account, email)) return { ok: false, status: 401 };
  if (resetUser !== undefined && (!current || current !== resetUser)) return stale;

  const previous = current && await get(loginKey(current), kv);
  const existing = current ? record(previous, current) : null;
  if (current) {
    if (!existing || existing.owner !== email || await get(byCode(existing.code), kv) !== current) return stale;
    if (!resetUser) return { ok: true, user: current };
  }

  const password = makePassword();
  const hashed = hashPassword(password);
  const now = new Date().toISOString();
  for (let attempt = 0; attempt < 8; attempt++) {
    // The prefix also keeps old family indexes from ever reusing these names.
    const user = current || "slp" + makeUsername();
    const code = existing?.code || "sp" + crypto.randomBytes(10).toString("hex");
    const next: LoginRecord = {
      v: 1, user, code, owner: email, personal: true, inv: "", cid: "", own: false, ...hashed,
      createdAt: existing?.createdAt || now, usedAt: existing?.usedAt || "", changedAt: existing ? now : "",
    };
    const result = await kv(["EVAL", SAVE, 6, accountKey, byOwner(email), loginKey(user), byCode(code),
      failKey(user), "slpsessfrom:" + email, account, user, previous || "", JSON.stringify(next), session.iat || 0]);
    if (result === 1) return { ok: true, user, password };
    if (result === -1) return { ok: false, status: 401 };
    if (result === 2 && !current) continue;
    if (result !== 0) throw new Error("Could not store personal login");
    if (current) return stale;
    // Two tabs opened together. Only the winner can display the secret.
    const winner = await get(byOwner(email), kv);
    if (!winner) return stale;
    const r = record(await get(loginKey(winner), kv), winner);
    return r && r.owner === email && await get(byCode(r.code), kv) === winner
      ? { ok: true, user: winner } : stale;
  }
  throw new Error("Could not allocate personal login");
}

// Prepare the login part of the final atomic account deletion. The script
// compares this index and record again, even if the index was empty.
export async function personalLoginSnapshot(email: string, kv: Kv) {
  const user = await get(byOwner(email), kv);
  const raw = user && await get(loginKey(user), kv);
  const r = user ? record(raw, user) : null;
  const keys = [byOwner(email)];
  if (r?.owner === email) keys.push(loginKey(r.user), byCode(r.code), failKey(r.user));
  return { keys, user: user || "", raw: raw || "" };
}
