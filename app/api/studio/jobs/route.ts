import type { NextRequest } from "next/server";
import { studioJobsRoute } from "@/lib/studioJobsHTTP";

export const runtime="nodejs";
export const dynamic="force-dynamic";

export async function POST(req:NextRequest) {
  return studioJobsRoute(req,"parent");
}
