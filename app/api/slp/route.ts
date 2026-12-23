import { NextRequest, NextResponse } from "next/server";
import { readSession, liveSession, kvConfigured, rosterKey, healLegacyRoster } from "@/lib/slpAuth";
import { readAllHomework, hwStatus, type Homework, type HomeworkRecord } from "@/lib/homework";
import { readFollowUpDates, readMeta, readInvites, readGone, readAccount, rosterCommand, type ChildMeta } from "@/lib/roster";
import { dashboardGate } from "@/lib/proGate";
import { loginsFor, studioSharingEnabled, studioShelfKey, type LoginSummary } from "@/lib/familyLogin";
import { clinicianStudioAccess } from "@/lib/studioAccess";

/**
 * SLP master roster — returns each family's latest progress for the SIGNED-IN
 * SLP's own code (slp:<code> → { childId: record }, written by /api/pilot),
 * with what the dashboard needs beside it: the clinician's own per-child
 * notes (slpmeta), each child's homework status (hw), and the invites that
 * have not been tapped yet.
 *
 * The roster holds children's names, ages and progress, so the code is derived
 * from the authenticated session — NOT from a query param. The clinic slug is a
 * public share slug (printed on every family link), so trusting ?code= let
 * anyone holding a link read the whole roster.
 *
 * What is merged and what wins. The device's roster row is practice truth
 * (reps, outcomes, streak, last sync) and is returned as-is. The clinician's
 * meta rides beside it under `meta`, never spliced INTO it: the name a
 * clinician typed on an invite and the name a parent typed at onboarding can
 * differ, and the dashboard should show both rather than have this route
 * pick. A child who was taken off — by the clinician, or by the family's
 * own "stop sharing" — is left out entirely, even if a stale device row is
 * still there: slpgone is the decision, the row is the leftover.
 *
 * Degrades gracefully: if no KV store is configured, returns configured:false so
 * the SLP page can still show the share link + handout.
 */
export const runtime = "nodejs";

type RosterRow = { childId?: string; at?: string; [k: string]: unknown };

/**
 * The assignment as the clinician wrote it. The device-facing fields
 * (/api/homework's publicHomework) plus createdAt and the above-norm flag —
 * the clinician was shown that flag when they assigned, so they see it here.
 */
function hwSummary(hw: Homework) {
  return {
    id: hw.id, title: hw.title, note: hw.note, sounds: hw.sounds, pos: hw.pos,
    repsPerDay: hw.repsPerDay, words: hw.words, start: hw.start, due: hw.due, by: hw.by,
    ...(hw.interests ? { interests: hw.interests } : {}),
    createdAt: hw.createdAt, aboveNorm: hw.aboveNorm,
  };
}

/**
 * status / assignment / days-practiced for one child. Days are shown only
 * for the assignment they were practiced against (the same id check
 * hwStatus makes), so last month's ledger never reads as this week's.
 */
function hwFor(rec: HomeworkRecord | undefined): { status: ReturnType<typeof hwStatus>; hw: ReturnType<typeof hwSummary> | null; days: Record<string, number> } {
  if (!rec) return { status: "none", hw: null, days: {} };
  const days = rec.hw && rec.progress && rec.progress.id === rec.hw.id ? rec.progress.days || {} : {};
  return { status: hwStatus(rec), hw: rec.hw ? hwSummary(rec.hw) : null, days };
}

// A former creator can still review or remove existing shares. Check presence
// in small batches inside the store so the roster never fetches any activity
// content. A recycled username must not inherit the previous login's shelf.
const SHELF_PRESENCE = `-- studio:shelf-presence
local flags = {}
for i, key in ipairs(KEYS) do
  flags[i] = 0
  local raw = redis.call("GET", key)
  if raw then
    local ok, saved = pcall(cjson.decode, raw)
    if ok and type(saved) == "table" and saved.createdAt == ARGV[i]
      and type(saved.activities) == "table" and #saved.activities > 0 then
      flags[i] = 1
    end
  end
end
return flags`;

async function sharedLogins(code: string, logins: LoginSummary[]) {
  const shared = new Set<LoginSummary>();
  for (let start = 0; start < logins.length; start += 16) {
    const batch = logins.slice(start, start + 16);
    const flags = await rosterCommand(["EVAL", SHELF_PRESENCE, batch.length,
      ...batch.map(l => studioShelfKey(code, l.user)), ...batch.map(l => l.createdAt)]).catch(() => null);
    if (Array.isArray(flags) && flags.length === batch.length) {
      batch.forEach((login, i) => { if (flags[i] === 1) shared.add(login); });
    }
  }
  return shared;
}

export async function GET(req: NextRequest) {
  // roster read requires the SLP's own session; the code comes from the
  // authenticated account, never the query string.
  const s = await liveSession(readSession(req));
  if (!s) return NextResponse.json({ ok: false, error: "sign in required" }, { status: 401 });
  if (!kvConfigured()) return NextResponse.json({ ok: true, configured: false, kids: [], invites: [] });
  // The caseload is what Sona Pro sells, for an account made from 12 Nov
  // 2026 (lib/proGate). 402 with needPlan: the page shows the plan instead.
  const locked = await dashboardGate(s.email);
  if (locked) return locked;
  const unavailable = () => NextResponse.json({ ok: false, error: "Couldn’t refresh your caseload. Try again." }, { status: 503 });
  const account = await readAccount(s.email, rosterCommand).catch(() => null);
  if (!account) return unavailable();
  const { code } = account;
  if (!code) return NextResponse.json({ ok: true, configured: true, kids: [], invites: [] });

  // Families who enrolled while the roster key was case-mismatched wrote to
  // slp:<UPPERCASE> and have been invisible here ever since. Pull them back
  // before reading — idempotent, and this is the screen where their absence
  // would otherwise look like "nobody signed up".
  await healLegacyRoster(code);

  const sharing = studioSharingEnabled();
  const result = await Promise.all([
    rosterCommand(["HGETALL", rosterKey(code)]),
    readMeta(code, rosterCommand),
    readFollowUpDates(code, rosterCommand),
    readAllHomework(code, rosterCommand),
    readGone(code, rosterCommand),
    readInvites(code, rosterCommand),          // pending only; drops index rows whose 30-day data key has expired
    loginsFor(code, rosterCommand),            // each family login's username and whether the family chose its own password; never a password
    sharing && clinicianStudioAccess(s.email).catch(() => false),
  ]).catch(() => null);
  if (!result || !Array.isArray(result[0])) {
    return unavailable();
  }
  const [flat, meta, followUps, homework, gone, invites, logins, studioEnabled] = result;
  const shared = sharing && !studioEnabled ? await sharedLogins(code, Object.values(logins)) : null;
  function dashboardLogin(field: string) {
    const login = logins[field];
    if (!login || !shared) return login || null;
    if (shared.has(login)) return { ...login, studioHasActivities: true };
    const { user, own, createdAt, usedAt } = login;
    return { user, own, createdAt, usedAt };
  }

  // The hash FIELD is the child's id; the row's own childId is what the
  // device claimed, and the two agree except for malformed rows we skip.
  const rows = new Map<string, RosterRow>();
  if (Array.isArray(flat)) {
    for (let i = 0; i < flat.length; i += 2) {
      try {
        rows.set(String(flat[i]), JSON.parse(String(flat[i + 1])) as RosterRow);
      } catch {
        // skip malformed
      }
    }
  }

  // A child whose device claimed an invite but has not synced yet exists only
  // in meta (joinedAt, no practice, no name yet — the parent types that at
  // onboarding and the first sync brings it). They get a row with
  // `synced: false` so the clinician can see the tap landed.
  const ids = new Set<string>([...rows.keys(), ...Object.keys(meta)]);
  const kids: (RosterRow & { childId: string; synced: boolean; meta: ChildMeta | null; hw: ReturnType<typeof hwFor> })[] = [];
  for (const childId of ids) {
    if (gone.has(childId)) continue;
    const row = rows.get(childId);
    kids.push({
      ...(row || {}),
      childId,
      synced: !!row,
      meta: meta[childId] || null,
      followUpDate: followUps.get(childId) || null,
      hw: hwFor(homework[childId]),
      login: dashboardLogin("cid:" + childId),
    });
  }
  kids.sort((a, b) => String(b.at || "").localeCompare(String(a.at || "")));

  return NextResponse.json({
    ok: true,
    ...(studioEnabled ? { studioEnabled: true } : {}),
    configured: true,
    kids,
    // Pending invites only — readInvites skips claimed index rows (a claimed
    // invite is a child now, listed above under the childId that claimed it,
    // and its label was discarded at the claim). Each carries expiresAt so
    // the page can say when it deletes itself.
    invites: invites.map((i) => ({
      token: i.token, label: i.label, age: i.age, sounds: i.sounds, pos: i.pos,
      repsPerDay: i.repsPerDay, note: i.note, createdAt: i.createdAt, expiresAt: i.expiresAt,
      ...(i.interests ? { interests: i.interests } : {}),
      ...(i.useFamilySounds ? { useFamilySounds: true } : {}),
      login: dashboardLogin("inv:" + i.token),
    })),
  });
}
