// The API may be gone by the time the writer finishes. A separate worker
// owns a job exactly once. It never retries an ambiguous provider call.
import { createCipheriv, createDecipheriv, createHmac, randomBytes, randomUUID } from "node:crypto";
import { kvCmd, liveSession } from "@/lib/slpAuth";
import { originals } from "@/lib/studio";
import { studioRecipient, type LoginRef } from "@/lib/familyLogin";
import { clinicianShelf, MAX_SHARED } from "@/lib/studioSharing";
import { dashboardGate } from "@/lib/proGate";
import { clinicianStudioAccess } from "@/lib/studioAccess";

// A complete earlier build (up to 99 seconds) can be ahead of us.
const WAIT = 180, RUN = 150, RESULT = 1800, KEEP = 86400;
const prefix = "studio:{original-jobs}:v1:";
const key = (id:string, part:string) => prefix + id + ":" + part;

export type JobOwner =
  | { kind:"parent"; actor:string }
  | { kind:"slp"; actor:string; ref:LoginRef; recipient:string; iat?:number; exp?:number };
type Input = {owner:JobOwner; original:unknown};
type Marker = {
  state:"queued" | "running" | "done"; at:number; binding:string; hash:string; lease?:string;
};
type Output = Awaited<ReturnType<ReturnType<typeof originals>["generateOriginal"]>>;
type Failure = { ok:false; status:number; error:string };
type Pending = { ok:true; state:"queued"|"running"; retryAfter:number };
type JobReply = Failure | Pending | (Extract<Output,{ok:true}> & {state:"ready"});

export function jobsEnabled() {
  return process.env.SONA_STUDIO_ENABLED==="1" && process.env.SONA_STUDIO_ORIGINALS==="1" &&
    process.env.SONA_STUDIO_JOBS==="1";
}

function encryptionKey() {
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
function digest(...fields:unknown[]) {
  return createHmac("sha256",process.env.SLP_AUTH_SECRET!)
    .update(JSON.stringify(["studio:jobs:v1",...fields])).digest("hex");
}
// Producers and consumers must agree on decryption, model and spend caps.
// A stale worker in the same KV instance must not advertise readiness or
// pick up an incompatible job. Keep request IDs stable during a rollout.
function channel() {
  const e=process.env;
  const id=digest("channel",e.SONA_STUDIO_JOBS_KEY,e.SONA_STUDIO_MODEL,
    e.SONA_STUDIO_INPUT_USD_PER_MTOK,e.SONA_STUDIO_OUTPUT_USD_PER_MTOK,
    e.SONA_STUDIO_ORIGINAL_MAX_USD,e.SONA_STUDIO_ORIGINAL_DAILY_USD,
    e.SONA_STUDIO_ORIGINAL_LONG_OUTPUT,e.SONA_STUDIO_HOURLY,e.SONA_STUDIO_DAILY);
  return {queue:key(id,"pending"),pulse:key(id,"worker")};
}

// Read-only offer preflight. A stale worker with a different pricing or
// encryption configuration uses a different channel and cannot satisfy it.
export async function jobsAvailableForSales() {
  if (!jobsReady()) return false;
  const { queue, pulse } = channel();
  const [heartbeat, depth] = await Promise.all([kvCmd(["GET",pulse]), kvCmd(["ZCARD",queue])]);
  return heartbeat === "1" && typeof depth === "number" && Number.isInteger(depth) && depth >= 0 && depth < 64;
}

function binding(owner:JobOwner) {
  return digest("binding",owner.kind,owner.actor,owner.kind==="slp"?owner.recipient:null);
}
function fingerprint(original:unknown) {
  // Swift's encoder doesn't guarantee object key order across app launches.
  const canonical=JSON.stringify(original,(_k,v)=>v && typeof v==="object" && !Array.isArray(v)
    ? Object.fromEntries(Object.keys(v).sort().map(k=>[k,v[k]])) : v);
  return digest("input",canonical);
}
function seal(context:string,value:Input|Output):string {
  const iv=randomBytes(12), cipher=createCipheriv("aes-256-gcm",encryptionKey()!,iv);
  cipher.setAAD(Buffer.from(context));
  const box=Buffer.concat([cipher.update(JSON.stringify(value),"utf8"),cipher.final()]);
  return Buffer.concat([iv,cipher.getAuthTag(),box]).toString("base64url");
}
function open(context:string,box:string):unknown {
  if (box.length>110000 || !/^[a-zA-Z0-9_-]+$/.test(box)) throw Error("Invalid job");
  const raw=Buffer.from(box,"base64url");
  const decipher=createDecipheriv("aes-256-gcm",encryptionKey()!,raw.subarray(0,12));
  decipher.setAAD(Buffer.from(context));
  decipher.setAuthTag(raw.subarray(12,28));
  const data=Buffer.concat([decipher.update(raw.subarray(28)),decipher.final()]);
  return JSON.parse(data.toString("utf8"));
}

// Use declared keys in one hash slot. Publishing a request places both
// its expiring encrypted body and its longer-lived deduplication marker.
// A duplicate is read-only even during a worker outage or quota lockout.
const ENQUEUE = `-- studio:jobs/enqueue
local current = redis.call("GET",KEYS[1])
if current then return current end
if redis.call("EXISTS",KEYS[4]) ~= 1 then return "offline" end
redis.call("ZREMRANGEBYSCORE",KEYS[3],"-inf",tonumber(ARGV[4])-tonumber(ARGV[5])*1000)
if redis.call("ZCARD",KEYS[3]) >= 64 then return "full" end
if tonumber(redis.call("GET",KEYS[5]) or "0") >= tonumber(ARGV[7]) then return "full" end
if redis.call("INCR",KEYS[5]) == 1 then redis.call("EXPIRE",KEYS[5],3600) end
redis.call("SET",KEYS[1],ARGV[2],"EX",ARGV[6])
redis.call("SET",KEYS[2],ARGV[3],"EX",ARGV[5])
redis.call("ZADD",KEYS[3],ARGV[4],ARGV[1])
redis.call("EXPIRE",KEYS[3],tonumber(ARGV[5])*2)
return ARGV[2]`;

const HEAD = `-- studio:jobs/head
redis.call("SET",KEYS[2],"1","EX",165)
redis.call("ZREMRANGEBYSCORE",KEYS[1],"-inf",ARGV[1])
return redis.call("ZRANGE",KEYS[1],0,0)[1]`;

// Take the encrypted request off the queue BEFORE any model call.
// If the process dies or the Redis reply is lost, the body is gone.
// No timeout, poll, new worker or re-delivery can reclaim it.
const CLAIM = `-- studio:jobs/claim
if redis.call("GET",KEYS[1]) ~= ARGV[2] then return nil end
if redis.call("ZREM",KEYS[3],ARGV[1]) ~= 1 then return nil end
local input = redis.call("GET",KEYS[2])
if not input then return nil end
redis.call("SET",KEYS[1],ARGV[3],"EX",ARGV[4])
redis.call("DEL",KEYS[2])
return input`;

const FINISH = `-- studio:jobs/finish
if redis.call("GET",KEYS[1]) ~= ARGV[1] then return 0 end
redis.call("SET",KEYS[2],ARGV[3],"EX",ARGV[5])
redis.call("SET",KEYS[1],ARGV[2],"EX",ARGV[4])
return 1`;

const failed=(status:number,error:string):Failure=>({ok:false,status,error});
const interrupted=()=>failed(503,"We couldn't confirm this build. Check its status before starting another.");
const expired=()=>failed(410,"This activity request has expired.");
const missing=()=>failed(404,"Activity request not found.");
const busy=()=>failed(429,"Studio is busy. Please try later.");

function marker(raw:unknown):Marker {
  if (typeof raw!=="string") throw Error("Job store unavailable");
  const m=JSON.parse(raw);
  if (!m || !Number.isSafeInteger(m.at) || !["queued","running","done"].includes(m.state) ||
      typeof m.binding!=="string" || typeof m.hash!=="string") throw Error("Invalid job state");
  return m;
}

export async function studioJob(owner:JobOwner,jobId:string,original?:unknown):Promise<JobReply> {
  if (!jobsReady()) return interrupted();
  const id=digest("id",owner.kind,owner.actor,jobId.toLowerCase());
  const meta=key(id,"meta"), body=key(id,"body"), result=key(id,"result");
  const scope=binding(owner);
  let raw:unknown;
  let hash:string|undefined;
  if (original!==undefined) {
    if (!originals().inputOK(original)) return failed(400,"Describe a fictional activity without private details.");
    hash=fingerprint(original);
    const at=Date.now(), queued:Marker={state:"queued",at,binding:scope,hash};
    const limit=Math.max(4,Math.min(48,Number(process.env.SONA_STUDIO_HOURLY??12)*2));
    const {queue,pulse}=channel();
    raw=await kvCmd(["EVAL",ENQUEUE,5,meta,body,queue,pulse,
      key(digest("rate",owner.kind,owner.actor),"count"),id,JSON.stringify(queued),
      seal(body,{owner,original}),at,WAIT,KEEP,limit]);
    if (raw==="offline") return failed(503,"The activity builder is offline.");
    if (raw==="full") return busy();
  } else raw=await kvCmd(["GET",meta]);

  if (raw===null) return missing();
  const m=marker(raw);
  if (m.binding!==scope) return missing();
  if (hash && m.hash!==hash) return failed(409,"This request ID already belongs to a different idea.");
  const age=Date.now()-m.at;
  if (m.state==="queued" && age>=WAIT*1000) return expired();
  if (m.state==="running" && age>=RUN*1000) return interrupted();
  if (m.state!=="done") return {ok:true,state:m.state,retryAfter:5};
  if (age>=RESULT*1000) return expired();
  const box=await kvCmd(["GET",result]);
  if (box===null) return expired();
  if (typeof box!=="string") return interrupted();
  const answer=open(result,box) as Output;
  if (!answer.ok) return answer;
  const activity=originals().readOriginal(answer.activity);
  if (!activity) return interrupted();
  return {ok:true,state:"ready",activity,source:answer.source,usage:answer.usage};
}

async function build({owner,original}:Input):Promise<Output> {
  if (owner.kind==="slp") {
    const {actor:email,iat,exp,ref}=owner;
    if ((exp && exp<Date.now()) || !await liveSession({email,iat,exp})) return failed(401,"Sign in again.");
    const gate=await dashboardGate(email);
    if (gate && gate.status!==402) return interrupted();
    if (gate || !await clinicianStudioAccess(email)) return failed(402,"Your plan doesn’t include Studio.");
    const shelf=await clinicianShelf(email,ref);
    if (!shelf || studioRecipient(shelf.rec)!==owner.recipient || shelf.activities.length>=MAX_SHARED) {
      return failed(409,"Check the family login and available space again.");
    }
  }
  // The request route verified the parent's current transaction. No
  // transaction or browser cookie ever travels through the queue.
  return originals().generateOriginal(original,owner.actor);
}

// One call consumes at most one job. The standalone worker repeatedly calls
// this outside the HTTP lifecycle. A GET/status check cannot run a writer.
export async function runStudioJob():Promise<boolean> {
  if (process.env.SONA_STUDIO_JOBS_WORKER!=="1" || !jobsReady()) throw Error("Worker not configured");
  const {queue,pulse}=channel();
  const id=await kvCmd(["EVAL",HEAD,2,queue,pulse,Date.now()-WAIT*1000]);
  if (id===null) return false;
  if (typeof id!=="string" || !/^[0-9a-f]{64}$/.test(id)) throw Error("Job store unavailable");
  const meta=key(id,"meta"), body=key(id,"body"), result=key(id,"result");
  const raw=await kvCmd(["GET",meta]);
  if (raw===null) return false;
  const before=marker(raw);
  if (before.state!=="queued" || Date.now()-before.at>=WAIT*1000) return false;
  const running:Marker={...before,state:"running",at:Date.now(),lease:randomUUID()};
  const claim=JSON.stringify(running);
  const input=await kvCmd(["EVAL",CLAIM,3,meta,body,queue,id,raw as string,claim,KEEP]);
  if (input===null) return false;
  if (typeof input!=="string") throw Error("Could not confirm job claim");
  let outcome:Output;
  try {
    const request=open(body,input) as Input;
    if (binding(request.owner)!==before.binding || fingerprint(request.original)!==before.hash) {
      throw Error("Request changed");
    }
    outcome=await build(request);
  } catch { outcome=interrupted(); }
  const done:Marker={...before,state:"done",at:Date.now()};
  const saved=await kvCmd(["EVAL",FINISH,2,meta,result,claim,JSON.stringify(done),seal(result,outcome),KEEP,RESULT]);
  if (saved!==1) throw Error("Could not confirm job completion");
  return true;
}
