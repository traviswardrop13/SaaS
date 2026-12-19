import { NextRequest } from "next/server";
import { founderGate } from "@/lib/founder";
import { creatorPay } from "@/lib/creatorConfig";
import { founderVideos, reviewVideo, videoFailure, videoInput, videoProof, videoReply } from "@/lib/creatorVideos";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export async function GET(req: NextRequest) {
  const denied = founderGate(req);
  if (denied) return denied;
  try {
    const query = new URL(req.url).searchParams;
    const id = query.get("id");
    if (id !== null) return videoReply({ ok: true, screenshot: await videoProof(id, Number(query.get("version"))) });
    return videoReply({ ok: true, pay: creatorPay, ...await founderVideos() });
  } catch (error) {
    return videoFailure(error);
  }
}

export async function POST(req: NextRequest) {
  const denied = founderGate(req);
  if (denied) return denied;
  try {
    return videoReply({ ok: true, video: await reviewVideo(await videoInput(req)) });
  } catch (error) {
    return videoFailure(error);
  }
}
