// Short-lived operator service for the private iPhone build only.
// This branch is not for merging. No purchase proof, family identity, raw
// audio, profile metadata or credentials are accepted as part of the body.
import Anthropic from "@anthropic-ai/sdk";
import { NextRequest, NextResponse } from "next/server";
import { createHash, timingSafeEqual } from "node:crypto";
import { generateOriginal, originalsAvailableForSales, type StudioOperator } from "@/lib/studioOriginal";
import { kvCmd } from "@/lib/slpAuth";
import { RL_SPEND_SCRIPT } from "@/lib/rateLimit";

export const dynamic = "force-dynamic";
export const runtime = "nodejs";
export const maxDuration = 120;
const verifier = "b15d84faafa9dd75ea5a01cdf3765ef7f0eb5e03aa685937d42c8786193bca4a";
const controlVerifier = "25932b82245d1cb8eb62344cb5cfd55d95b2df724056259ca027dfd1c27babaa";
const expires = Date.parse("2026-12-23T06:59:59Z");
const prefix = "studio:operator:v1:" + verifier.slice(0,24);
const headers = { "Cache-Control": "private, no-store", "X-Robots-Tag": "noindex" };
const reply = (body:object, status:number) => NextResponse.json(body, {status,headers});
const unavailable = () => reply({ok:false,error:"Studio is unavailable."},404);
const invalid = () => reply({ok:false,error:"Please check your fictional idea."},400);

function authorize(req: NextRequest, expected=verifier) {
  if (process.env.VERCEL_ENV !== "preview" ||
      process.env.VERCEL_GIT_COMMIT_REF !== "codex/sona-writer-phone-dec18" ||
      Date.now() >= expires || req.nextUrl.search || req.headers.has("origin")) return false;
  const auth = req.headers.get("authorization") ?? "";
  if (!/^Bearer [0-9a-f]{64}$/.test(auth)) return false;
  return timingSafeEqual(createHash("sha256").update(auth.slice(7)).digest(),Buffer.from(expected,"hex"));
}

// One immutable ledger across all deployments and midnight boundaries.
// Its seven-day expiry is longer than the session. An uncertain provider
// result holds the entire per-build allowance. No raw user data is stored.
const model = "claude-sonnet-4-6";
const maxAttempts = 32;
const attempts = prefix + ":attempts";
const grantKey = prefix + ":grant";
async function trialSettings(): Promise<StudioOperator> {
  const granted = await kvCmd(["GET",grantKey]);
  const allowance = granted === "2" || granted === "5" ? granted : "0";
  return {
    ledger: prefix + ":budget",
    attempts,
    settings: {
      NODE_ENV: "production",
      ANTHROPIC_API_KEY: process.env.ANTHROPIC_API_KEY,
      SLP_AUTH_SECRET: undefined,
      SONA_STUDIO_ENABLED: "1", SONA_STUDIO_ORIGINALS:"1",
      SONA_STUDIO_MODEL:model,
      SONA_STUDIO_INPUT_USD_PER_MTOK:"3", SONA_STUDIO_OUTPUT_USD_PER_MTOK:"15",
      SONA_STUDIO_ORIGINAL_MAX_USD:"0.45", SONA_STUDIO_ORIGINAL_DAILY_USD:allowance,
      SONA_STUDIO_DAILY:String(maxAttempts), SONA_STUDIO_HOURLY:String(maxAttempts)
    },
    async reserve() {
      if (Date.now() >= expires || allowance === "0" || await kvCmd(["GET",grantKey]) !== allowance) return false;
      const count = await kvCmd(["EVAL",RL_SPEND_SCRIPT,1,attempts,1,maxAttempts,604800]);
      return typeof count === "number" && count > 0 && count <= maxAttempts;
    }
  };
}
export async function GET(req:NextRequest) {
  if (!authorize(req)) return unavailable();
  try {
    if (await originalsAvailableForSales(await trialSettings())) return reply({ok:true, entitlement:"operator"},200);
  } catch {}
  return reply({ok:false,error:"Writer unavailable."},503);
}
export async function POST(req:NextRequest) {
  if (!authorize(req)) return unavailable();
  if (req.headers.get("content-type")?.split(";")[0].trim().toLowerCase()!=="application/json") return invalid();
  const max = 48 * 1024;
  const reader = req.body?.getReader();
  if (!reader || Number(req.headers.get("content-length"))>max) return invalid();
  let body:Record<string,unknown>;
  try {
    let size = 0;
    const parts:Uint8Array[]=[];
    for (;;) {
      const {value,done}=await reader.read();
      if (done) break;
      size+=value.byteLength;
      if (size>max) { void reader.cancel().catch(()=>{}); return invalid(); }
      parts.push(value);
    }
    body=JSON.parse(Buffer.concat(parts).toString("utf8"));
    if (!body || typeof body!=="object" || Array.isArray(body) || !body.original ||
        Object.keys(body).some(key=>key!=="original" && key!=="wordPack")) return invalid();
  } catch { return invalid(); }
  try {

    const steps:string[]=[];
    const test:StudioOperator={...await trialSettings(),note:tag=>{steps.push(tag)}};
    const result=await generateOriginal(body.original,"device-review",undefined,body.wordPack,test);
    if (!result.ok) {
      const failure=reply({ok:false, error:result.error},result.status);
      failure.headers.set("X-Operator-Step",steps.join(","));
      return failure;
    }
    return reply(result,200);
  } catch { return reply({ok:false,error:"Writer unavailable."},503); }
}

// A separate, short-lived operator control can pause or set the lifetime
// ceiling. It is never installed on the phone. No call can reset usage.
export async function PUT(req:NextRequest) {
  if (!authorize(req,controlVerifier)) return unavailable();
  const grant=req.headers.get("x-operator-test-limit");
  if (!grant || !["0","2","5"].includes(grant) || Number(req.headers.get("content-length"))>0) return invalid();
  // The hosted adapter supplies an empty stream even for a bodyless PUT.
  if (req.body) {
    const reader=req.body.getReader();
    try {
      for(;;) {
        const {done,value}=await reader.read();
        if (done) break;
        if (value.byteLength) { void reader.cancel().catch(()=>{}); return invalid(); }
      }
    } catch { return invalid(); }
  }
  try {
    const stored=await kvCmd(["SET",grantKey,grant,"EX",604800]);
    if (stored==="OK" && await kvCmd(["GET",grantKey])===grant)
      return reply({ok:true,limit:grant},200);
  } catch {}
  return reply({ok:false},503);
}
export async function HEAD(req:NextRequest) {
  if (!authorize(req,controlVerifier)) return new NextResponse(null,{status:404,headers});
  try {
    const v=await kvCmd(["GET",grantKey]);
    const amounts=await kvCmd(["HMGET",prefix+":budget","allocatedMicros","estimatedMicros","calls","completed","uncertain"]);
    if (v===undefined || !Array.isArray(amounts) || amounts.length!==5 ||
        !amounts.every(y=>y===null || /^\d+$/.test(String(y)))) throw Error("unavailable");
    let access = "unchecked";
    // Control-only preflight. This reads model metadata and sends no prompts.
    if (req.headers.get("x-operator-check-model")==="1") {
      const client=new Anthropic({apiKey:process.env.ANTHROPIC_API_KEY,authToken:null,
        baseURL:"https://api.anthropic.com",timeout:8000,maxRetries:0,logLevel:"off"});
      try {
        const details=await client.models.retrieve(model);
        access=details.id.startsWith(model)?"verified":"mismatch";
      } catch(error) {
        access=error instanceof Anthropic.APIError ? String(error.status ?? "unknown") : "unavailable";
      }
    }
    return new NextResponse(null,{status:200,headers:{...headers,
      "X-Operator-Model":access,
      "X-Operator-API":process.env.ANTHROPIC_API_KEY?.trim()?"ready":"missing",
      "X-Operator-Limit":v==="2"||v==="5"?v:"0",
      "X-Operator-Usage":amounts.map(y=>y??0).join(",")}});
  } catch {return new NextResponse(null,{status:503,headers});}
}
