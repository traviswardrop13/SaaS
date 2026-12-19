import { creatorSession } from "@/lib/creatorAccess";
import { submitVideo, videoEarnings, videoFailure, videoInput, videoReply } from "@/lib/creatorVideos";
import { rateLimit } from "@/lib/rateLimit";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

async function handle(req: Request, submit: boolean) {
  try {
    const creator = await creatorSession(req);
    if (!creator) return videoReply({ ok: false, error: "Please sign in." }, 401);
    if (!creator.approved || !creator.approvedAt || creator.removed) return videoReply({ ok: false, error: "Creator approval required." }, 403);
    if (!submit) return videoReply({ ok: true, ...await videoEarnings(creator.email) });
    const limited = await rateLimit(req, { key: "creatorvideos", limit: 60, windowSec: 3600, v6prefix: true });
    if (limited) return limited;
    const video = await submitVideo(creator.email, creator.approvedAt, await videoInput(req, true));
    return videoReply({ ok: true, video });
  } catch (error) {
    return videoFailure(error);
  }
}

export function GET(req: Request) { return handle(req, false); }
export function POST(req: Request) { return handle(req, true); }
