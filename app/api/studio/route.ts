import { NextRequest, NextResponse } from "next/server";
import { foreignOrigin } from "@/lib/origin";
import { rateLimit } from "@/lib/rateLimit";
import { readBrief, generateStudio, originals } from "@/lib/studio";
import { parentStudioActor, parentStudioProduct } from "@/lib/studioAccess";
import { jobsAvailableForSales } from "@/lib/studioJobs";

export const dynamic = "force-dynamic";
export const runtime = "nodejs";
export const maxDuration = 120;

const MAX_BODY = 64 * 1024; // signed transaction plus one optional prior manuscript
const headers = { "Cache-Control": "private, no-store" };
const fail = (status: number, error: string) => NextResponse.json({ ok: false, error }, { status, headers });

// A sales build asks before displaying the monthly offer and again before
// buying. This grants no access, exposes no configuration and never charges.
export async function GET(req: NextRequest) {
  if (process.env.SONA_STUDIO_ENABLED !== "1") return fail(404, "Studio is unavailable.");
  const paused = () => fail(503, "Studio is unavailable.");
  try {
    const product = parentStudioProduct();
    if (!product) return paused();
    const limited = await rateLimit(req, { key: "studio-offer", limit: 60, windowSec: 60,
      v6prefix: true, hashKey: process.env.SLP_AUTH_SECRET });
    if (limited) return paused();
    if (!await originals().originalsAvailableForSales()) return paused();
    if (process.env.SONA_STUDIO_JOBS === "1" && !await jobsAvailableForSales()) return paused();
    return NextResponse.json({ ok: true, product }, { headers });
  } catch { return paused(); }
}

export async function POST(req: NextRequest) {
  if (process.env.SONA_STUDIO_ENABLED !== "1") return fail(404, "Studio is unavailable.");
  if (foreignOrigin(req)) return fail(403, "Please open Studio in Sona.");
  if (req.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "application/json") {
    return fail(415, "Studio needs JSON.");
  }
  const limited = await rateLimit(req, { key: "studio", limit: 20, windowSec: 60, v6prefix: true });
  if (limited) return limited;
  const tooLarge = () => fail(413, "This request is too large.");
  if (Number(req.headers.get("content-length")) > MAX_BODY) return tooLarge();
  let body: Record<string, unknown>;
  try {
    const reader = req.body?.getReader();
    if (!reader) return fail(400, "Missing activity.");
    const chunks: Uint8Array[] = [];
    let bytes = 0;
    for (;;) {
      const part = await reader.read();
      if (part.done) break;
      bytes += part.value.byteLength;
      if (bytes > MAX_BODY) { void reader.cancel().catch(() => {}); return tooLarge(); }
      chunks.push(part.value);
    }
    body = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    if (!body || typeof body !== "object" || Array.isArray(body)) return fail(400, "Invalid activity.");
    if (!("original" in body) && bytes > 28 * 1024) return tooLarge();
    if (Object.keys(body).some(k => k !== "transaction" && k !== ("original" in body ? "original" : "brief"))) {
      return fail(400, "Invalid activity.");
    }
  } catch { return fail(400, "Invalid activity."); }

  const brief = "original" in body ? null : readBrief(body.brief);
  if (!brief && !("original" in body)) return fail(400, "Choose a sound and a favorite theme.");
  try {
    const actor = await parentStudioActor(body.transaction);
    if (!actor) return fail(401, "Please restore your Studio subscription and try again.");
    if (!brief) {
      const result = await originals().generateOriginal(body.original, actor);
      if (!result.ok) return fail(result.status, result.error);
      return NextResponse.json(result, { headers });
    }
    const { activity, source } = await generateStudio(brief, actor);
    return NextResponse.json({ ok: true, activity, source }, { headers });
  } catch {
    return fail(503, "Studio is unavailable right now. Please try again soon.");
  }
}
