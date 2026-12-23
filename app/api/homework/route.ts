import { NextRequest, NextResponse } from "next/server";
import { readTicket, ticketOwnsChild, kvCmd, kvConfigured } from "@/lib/slpAuth";
import { readHomeworkRow, writeHomework, isActive, familyDay, type Homework } from "@/lib/homework";
import { readGames } from "@/lib/childGames";
import { goneKey } from "@/lib/roster";
import { rateLimit } from "@/lib/rateLimit";

/**
 * The family's half of homework: a child's device asks what it should be
 * practicing, and reports back how much of it happened.
 *
 * POST, not GET, because the credential travels in the body — a ticket in a
 * query string lands in every access log between here and the phone.
 *
 * WHAT COMES BACK IS DELIBERATELY THIN. The assignment and nothing else: no
 * name, no age, no other child, no roster. A device holding a valid ticket is
 * a family this clinician invited, not a clinician — it gets its own homework
 * and cannot enumerate the caseload.
 *
 * WHAT GOES UP IS THINNER. A rep count for today. No audio, ever — there is no
 * mechanism in this route or anywhere else that could accept one — and no
 * child's name, because the roster already has whatever the parent consented
 * to share and this endpoint has no business restating it.
 */
export const runtime = "nodejs";

const REPS_MAX = 5000;

/** Only the fields a child's device has any use for. */
function publicHomework(hw: Homework) {
  return {
    id: hw.id,
    title: hw.title,
    note: hw.note,
    sounds: hw.sounds,
    ...(hw.interests ? { interests: hw.interests } : {}),
    pos: hw.pos,
    repsPerDay: hw.repsPerDay,
    words: hw.words,
    start: hw.start,
    due: hw.due,
    by: hw.by,
  };
}

export async function POST(req: NextRequest) {
  const rl = await rateLimit(req, { key: "hw", limit: 240, windowSec: 3600 });
  if (rl) return rl;

  let body: Record<string, unknown> = {};
  try {
    body = (await req.json()) as Record<string, unknown>;
  } catch {
    return NextResponse.json({ ok: true, hw: null });
  }

  const code = String(body.code || "").toLowerCase().replace(/[^a-z0-9_-]/g, "").slice(0, 40);
  const childId = String(body.childId || "").replace(/[^a-zA-Z0-9_-]/g, "").slice(0, 60);
  const ticket = String(body.ticket || "");
  if (!code || !childId) return NextResponse.json({ ok: true, hw: null });

  // No ticket, no read. A device that never passed the clinician's code+key
  // check has no standing to ask what their caseload is practicing.
  const t = readTicket(ticket, code);
  if (!t) return NextResponse.json({ ok: false, error: "not enrolled" }, { status: 401 });
  if (t.cid && t.cid !== childId) return NextResponse.json({ ok: false, error: "not enrolled" }, { status: 401 });
  const unavailable = () => NextResponse.json({ ok: false, error: "Try syncing again." }, { status: 503 });
  if (!kvConfigured()) return unavailable();
  if (!t.cid && !(await ticketOwnsChild(ticket, childId))) {
    return NextResponse.json({ ok: false, error: "not enrolled" }, { status: 401 });
  }

  const day = familyDay(body.day);
  const reps = Math.max(0, Math.min(REPS_MAX, parseInt(String(body.reps), 10) || 0));
  const forId = String(body.forId || "");
  try {
    for (let attempt = 0; attempt < 3; attempt++) {
      const gone = await kvCmd(["HEXISTS", goneKey(code), childId]);
      if (gone === 1) return NextResponse.json({ ok: true, hw: null, games: null });
      if (gone !== 0) return unavailable();
      const { raw, record: rec } = await readHomeworkRow(code, childId);
      // Game restrictions last until the clinician changes them, even between assignments.
      const games = await readGames(code, childId);
      if (!rec.hw || !isActive(rec.hw, day)) return NextResponse.json({ ok: true, hw: null, games });
      if (raw && reps > 0 && rec.hw.repsPerDay > 0 && forId === rec.hw.id) {
        const prog = rec.progress?.id === forId ? rec.progress : { id: forId, days: {}, updatedAt: "" };
        if (reps > (prog.days[day] || 0)) {
          prog.days[day] = Math.max(prog.days[day] || 0, reps);
          prog.updatedAt = new Date().toISOString();
          if (!(await writeHomework(code, childId, { hw: rec.hw, progress: prog }, raw))) continue;
        }
      }
      return NextResponse.json({ ok: true, hw: publicHomework(rec.hw), games });
    }
  } catch {
    return unavailable();
  }
  return unavailable();
}
