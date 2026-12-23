import { NextRequest, NextResponse } from "next/server";
import { jobsReady } from "@/lib/studioJobs";
import { liveSession, readSession, safeEqualStr } from "@/lib/slpAuth";
import { studioRecipient } from "@/lib/familyLogin";
import { dashboardGate } from "@/lib/proGate";
import { clinicianStudioAccess } from "@/lib/studioAccess";
import { generateStudio, readActivity, readBrief, originals } from "@/lib/studio";
import { buildImagine, imagineEnabled } from "@/lib/studioImagine";
import {
  clinicianShelf, MAX_SHARED, openDraft, saveShelf, signDraft, studioBody, studioError, studioJson, studioRef, unavailable,
} from "@/lib/studioSharing";

export const runtime = "nodejs";
export const maxDuration = 120;

async function canCreate(email: string) {
  const locked = await dashboardGate(email);
  if (locked && locked.status !== 402) throw Error("Plan unavailable");
  return !locked && await clinicianStudioAccess(email);
}

function capabilities(allowed: boolean) {
  const queued = process.env.SONA_STUDIO_JOBS === "1";
  const canCreateOriginal = allowed && (queued ? jobsReady() : originals().originalsReady());
  return {
    canCreate: allowed, canCreateOriginal,
    ...(queued && canCreateOriginal ? { queueOriginals: true } : {}),
    ...(allowed && imagineEnabled() ? { canImagine: true } : {}),
  };
}

export async function POST(req: NextRequest) {
  try {
    const body = await studioBody(req, "slp");
    if (body instanceof NextResponse) return body;
    const session = await liveSession(readSession(req));
    if (!session) return studioError("Sign in to your dashboard.", 401);
    const { action } = body;
    const ref = studioRef(body);
    if (!ref || (action !== "create" && action !== "publish" && action !== "list" && action !== "remove")) {
      return studioError("Choose one family login and an action.");
    }
    if ("original" in body && (action !== "create" ||
        Object.keys(body).some(k => !["action","recipient","cid","inv","original"].includes(k)))) {
      return studioError("Check the original activity request.");
    }
    if ("imagine" in body) {
      if (!imagineEnabled()) return studioError("This editor is unavailable.", 404);
      if (action !== "create" || Object.keys(body).some(k =>
        !["action","recipient","cid","inv","imagine"].includes(k))) {
        return studioError("Check the activity request.");
      }
    }
    const shelf = await clinicianShelf(session.email, ref);
    if (!shelf) return studioError("This family login is no longer available.", 404);
    const { activities, rec } = shelf;
    // A cid or invite identifies a roster row. Its current login might no
    // longer be the one this tab showed when the clinician selected it.
    const recipient = studioRecipient(rec);
    if (!recipient || typeof body.recipient !== "string" || !safeEqualStr(recipient, body.recipient)) {
      return studioError("This family login changed. Reload your caseload and check the login again.", 409);
    }
    // An expired plan or billing outage must never block revocation.
    if (action === "remove") {
      const kept = activities.filter(a => a.id !== body.id);
      if (kept.length === activities.length) return studioError("Activity not found.", 404);
      if (!await saveShelf(shelf, kept)) return studioError("This list changed. Reload and try again.", 409);
      return studioJson({ ok: true, activities: kept, ...capabilities(await canCreate(session.email).catch(() => false)) });
    }
    if (action === "list") {
      return studioJson({ ok: true, activities, ...capabilities(await canCreate(session.email).catch(() => false)) });
    }
    if (!await canCreate(session.email)) return studioError("Your plan doesn’t include Studio.", 402);
    if (activities.length >= MAX_SHARED) return studioError("Remove an activity before adding another. This family has eight.", 409);

    if (action === "create") {
      if ("imagine" in body) {
        const activity = buildImagine(body.imagine);
        if (!activity) return studioError("Choose a supported cast, setting and four moves.");
        return studioJson({ ok: true, source: "imagine", activity, draft: signDraft(rec, activity) });
      }
      if ("original" in body) {
        const result = await originals().generateOriginal(body.original, session.email);
        if (!result.ok) return studioError(result.error, result.status);
        const activity = readActivity(result.activity);
        if (!activity) return unavailable();
        return studioJson({ ...result, activity, draft: signDraft(rec, activity) });
      }
      const brief = readBrief(body.brief);
      if (!brief) return studioError("Choose a sound and an interest.");
      const generated = await generateStudio(brief, session.email);
      const activity = readActivity(generated.activity);
      if (!activity) return unavailable();
      return studioJson({ ok: true, activity, draft: signDraft(rec, activity), source: generated.source });
    }

    const activity = openDraft(rec, body.draft);
    if (!activity) return studioError("That preview is no longer valid. Make a new one.");
    if (activities.some(a => a.id === activity.id)) return studioError("Already shared with this family.", 409);
    const next = [activity, ...activities];
    if (!await saveShelf(shelf, next)) return studioError("This list changed. Reload and try again.", 409);
    return studioJson({ ok: true, activities: next, ...capabilities(true) });
  } catch { return unavailable(); }
}
