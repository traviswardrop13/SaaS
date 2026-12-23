import { NextRequest, NextResponse } from "next/server";
import { foreignOrigin } from "@/lib/origin";
import { rateLimit } from "@/lib/rateLimit";
import { liveSession, readSession, safeEqualStr } from "@/lib/slpAuth";
import { studioRecipient, studioSharingEnabled, type LoginRecord } from "@/lib/familyLogin";
import { clinicianStudioAccess, parentStudioActor } from "@/lib/studioAccess";
import { dashboardGate } from "@/lib/proGate";
import { clinicianShelf, MAX_SHARED, signDraft, studioError, studioJson, studioRef } from "@/lib/studioSharing";
import { type JobOwner, jobsEnabled, jobsReady, studioJob } from "@/lib/studioJobs";

const invalid=()=>studioError("Check the activity request.");
const unavailable=()=>studioError("Studio is unavailable. Check the request status before starting another.",503);

// Both clients can send a prior manuscript. Read a bounded envelope before
// selecting the rate bucket so status reads never spend creation quota.
async function jobBody(req: NextRequest):Promise<Record<string,unknown>|NextResponse> {
  if (foreignOrigin(req)) return studioError("Open Studio from Sona.",403);
  if (req.headers.get("content-type")?.split(";")[0].trim().toLowerCase()!=="application/json") {
    return studioError("Studio needs JSON.",415);
  }
  const max=65536;
  const tooLarge=()=>studioError("This request is too large.",413);
  if (Number(req.headers.get("content-length"))>max) return tooLarge();
  try {
    const reader=req.body?.getReader();
    if (!reader) return invalid();
    const chunks:Uint8Array[]=[];
    let bytes=0;
    for (;;) {
      const part=await reader.read();
      if (part.done) break;
      bytes+=part.value.byteLength;
      if (bytes>max) {void reader.cancel().catch(()=>{});return tooLarge();}
      chunks.push(part.value);
    }
    const body=JSON.parse(Buffer.concat(chunks).toString("utf8"));
    if (!body || typeof body!=="object" || Array.isArray(body)) return invalid();
    if (bytes>32768 && !(body.action==="create" && "original" in body)) return tooLarge();
    return body;
  } catch {return invalid();}
}

// The owner and destination are re-established from live credentials for
// every request. The job ID alone grants no access. No ownership fields
// are accepted from a body as proof, even on a retry or a status poll.
export async function studioJobsRoute(req:NextRequest,channel:"parent"|"slp") {
  try {
    if (!jobsEnabled()) return studioError("Studio is unavailable.",404);
    if (!jobsReady() || (channel==="slp" && !studioSharingEnabled())) return unavailable();
    const body=await jobBody(req);
    if (body instanceof NextResponse) return body;
    const {action,jobId}=body;
    const fields=["jobId","action",...(channel==="parent"?["transaction"]:["recipient","cid","inv"])];
    if (action==="create") fields.push("original");
    if (typeof jobId!=="string" || !/^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i.test(jobId) ||
        (action!=="create" && action!=="status") || (action==="create" && !body.original) ||
        Object.keys(body).some(k=>!fields.includes(k))) return invalid();

    const bucket=action==="status" ? {key:"studio-jobs-"+channel+"-status",limit:120,windowSec:60} :
      channel==="slp" ? {key:"studio-slp",limit:240,windowSec:3600} : {key:"studio",limit:20,windowSec:60};
    const limited=await rateLimit(req,{...bucket,v6prefix:true});
    if (limited) {
      limited.headers.set("Cache-Control","no-store");
      return limited;
    }

    let owner:JobOwner, login:LoginRecord|undefined;
    if (channel==="parent") {
      const actor=await parentStudioActor(body.transaction);
      if (!actor) return studioError("Please restore Sona Premium and try again.",401);
      owner={kind:"parent",actor};
    } else {
      const session=await liveSession(readSession(req));
      if (!session) return studioError("Sign in to your dashboard.",401);
      const ref=studioRef(body);
      if (!ref || typeof body.recipient!=="string") return invalid();
      const shelf=await clinicianShelf(session.email,ref);
      if (!shelf) return studioError("This family login is unavailable.",404);
      login=shelf.rec;
      const recipient=studioRecipient(login);
      if (!recipient || !safeEqualStr(recipient,body.recipient)) return studioError("Check the family login again.",409);
      const gate=await dashboardGate(session.email);
      if (gate && gate.status!==402) return unavailable();
      if (gate || !await clinicianStudioAccess(session.email)) return studioError("Your plan doesn’t include Studio.",402);
      if (shelf.activities.length>=MAX_SHARED) return studioError("Remove an activity before adding another.",409);
      owner={kind:"slp",actor:session.email,ref,recipient,iat:session.iat,exp:session.exp};
    }

    const result=await studioJob(owner,jobId,action==="create"?body.original:undefined);
    // Mark a known terminal outcome, including an offline queue or stale
    // claim. An upstream 503 without this binding can still be polled.
    if (!result.ok) return studioJson({ok:false,jobId,state:"failed",error:result.error},result.status);
    if (result.state!=="ready") return studioJson({...result,jobId},202);
    // Redelivering a draft still requires the current login. Signing does
    // not publish anything. Only the existing explicit publish action can.
    return studioJson({...result,jobId,...(login?{draft:signDraft(login,result.activity)}:{})});
  } catch { return unavailable(); }
}
