// Shared by worker, queue and Premium preflight. Checking readiness needs
// only writer settings and KV. It must not touch accounts or family shelves.
import { createHmac } from "node:crypto";
import { kvCmd } from "@/lib/slpAuth";
import { originals } from "@/lib/studio";

const prefix = "studio:{original-jobs}:v1:";
export const key = (id:string, part:string) => prefix + id + ":" + part;

export function jobsEnabled() {
  return process.env.SONA_STUDIO_ENABLED==="1" && process.env.SONA_STUDIO_ORIGINALS==="1" &&
    process.env.SONA_STUDIO_JOBS==="1";
}

export function encryptionKey() {
  const secret=process.env.SONA_STUDIO_JOBS_KEY;
  if (!secret || !/^[a-f0-9]{64}$/i.test(secret) || secret===process.env.SLP_AUTH_SECRET ||
      secret===process.env.KV_REST_API_TOKEN || secret===process.env.UPSTASH_REDIS_REST_TOKEN) return null;
  return Buffer.from(secret,"hex");
}

export function jobsReady() {
  return jobsEnabled() && !!encryptionKey() && originals().originalsReady();
}

// Separate, domain-specific hashes. No child row, receipt, email, prompt,
// manuscript, family login or unprotected result in a key or receipt.
export function digest(...fields:unknown[]) {
  return createHmac("sha256",process.env.SLP_AUTH_SECRET!)
    .update(JSON.stringify(["studio:jobs:v1",...fields])).digest("hex");
}
// Producers and consumers must agree on decryption, model and spend caps.
// A stale worker in the same KV instance must not advertise readiness or
// pick up an incompatible job. Keep request IDs stable during a rollout.
export function channel() {
  const e=process.env;
  const id=digest("channel",e.SONA_STUDIO_JOBS_KEY,e.SONA_STUDIO_MODEL,
    e.SONA_STUDIO_INPUT_USD_PER_MTOK,e.SONA_STUDIO_OUTPUT_USD_PER_MTOK,
    e.SONA_STUDIO_ORIGINAL_MAX_USD,e.SONA_STUDIO_ORIGINAL_DAILY_USD,
    e.SONA_STUDIO_ORIGINAL_LONG_OUTPUT,e.SONA_STUDIO_HOURLY,e.SONA_STUDIO_DAILY);
  return {queue:key(id,"pending"),pulse:key(id,"worker")};
}

// Read-only worker preflight. A stale worker with a different pricing or
// encryption configuration uses a different channel and cannot satisfy it.
export async function jobsAvailableForCreation() {
  if (!jobsReady()) return false;
  const { queue, pulse } = channel();
  const [heartbeat, depth] = await Promise.all([kvCmd(["GET",pulse]), kvCmd(["ZCARD",queue])]);
  return heartbeat === "1" && typeof depth === "number" && Number.isInteger(depth) && depth >= 0 && depth < 64;
}
