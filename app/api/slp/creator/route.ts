import { creatorSession } from "@/lib/creatorAccess";
import { creatorPay } from "@/lib/creatorConfig";
import { creatorContent } from "@/lib/creatorContent";
import { latestCreatorTrends } from "@/lib/creatorTrends";
import { firstVideoUsed } from "@/lib/creatorVideos";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

function reply(body: object, status = 200) {
  return Response.json(body, { status, headers: { "Cache-Control": "private, no-store" } });
}

export async function GET(req: Request) {
  const unavailable = () => reply({ ok: false, error: "Please try again in a moment." }, 503);
  try {
    const session = await creatorSession(req);
    if (!session) return reply({ ok: false, error: "Please sign in again." }, 401);
    const { email, removed, approvedAt } = session;
    const content = approvedAt ? { ...creatorContent, trends: await latestCreatorTrends() } :
      { firstVideoUsed: removed || await firstVideoUsed(email) };
    return reply({ ok: true, approved: !!approvedAt, approvedAt, removed, now: new Date().toISOString(), pay: creatorPay, ...content });
  } catch { return unavailable(); }
}
