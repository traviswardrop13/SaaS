import { NextRequest, NextResponse } from "next/server";
import { configured, runDue } from "@/lib/nurture";
import { runReports } from "@/lib/report";
import { runWeekly } from "@/lib/weekly";
import { backfill, everyone, syncUnsubscribes } from "@/lib/contacts";
import { runRc } from "@/lib/revenuecat";
import { founderKey, sameSecret } from "@/lib/founder";
import { mailConfigured } from "@/lib/mail";
import { runBfDaily } from "@/lib/bfmail";
import { runCreatorTrends } from "@/lib/creatorTrends";
import { syncAllReferralRewards } from "@/lib/referral";

/**
 * Daily: sends the notes RevenueCat's news has queued ("Your free days end
 * soon", "We miss you at Sona": lib/revenuecat.ts), the welcome series'
 * day-after email to everyone it is due for (lib/nurture.ts), and on Monday
 * (Tuesday and Wednesday catch up) last week's progress report to every
 * household that asked for it (lib/report.ts), then the Monday email to every
 * other parent on the list, an example of that report (lib/weekly.ts). The
 * Vercel cron bearer, or FOUNDER_KEY in the x-founder-key header for a manual
 * run (never ?key=, which lands in logs and history; both compared in
 * constant time). A manual run with ?report=1 sends the report on any day, and
 * ?weekly=1 the Monday email (each still once an address a week).
 *
 * The email list (lib/contacts.ts, 16 Oct 2026) has two parts. First (45
 * seconds at most) the unsubscribes Sona's link still owes Resend, Kit's
 * leavers (every day while KIT_API_KEY is set) and the check both ways, so
 * nobody who left a broadcast gets the emails below. Last, with the time
 * that is left, the posts that did not fully land and a batch of the
 * addresses Sona held before Resend had the list. Neither is ever a reason
 * for the emails not to go.
 */
export const runtime = "nodejs";
export const maxDuration = 300;

export async function GET(req: NextRequest) {
  const started = Date.now();
  const auth = req.headers.get("authorization") || "";
  const cronSecret = process.env.CRON_SECRET || "";
  const okCron = Boolean(cronSecret) && sameSecret(auth, `Bearer ${cronSecret}`);
  const okManual = founderKey(req) === null;
  if (!okCron && !okManual) return NextResponse.json({ ok: false }, { status: 401 });
  // Start only after authentication. Run alongside the mail jobs so
  // research never uses up their deadline or depends on their credentials.
  const trends = runCreatorTrends(started);
  if (!configured()) {
    await trends;
    // names only, never values: this is how a founder finds out why no
    // welcome email went out
    const missing = ["UNSUB_SECRET", "EMAIL_POSTAL"].filter((k) => !(process.env[k] || "").trim());
    if (!mailConfigured()) missing.unshift("GHL_API_TOKEN and GHL_LOCATION_ID (or RESEND_API_KEY)");
    return NextResponse.json({ ok: false, error: "Not set in Vercel: " + missing.join(", ") }, { status: 500 });
  }
  const said = (e: unknown) => ({ ok: false, detail: e instanceof Error ? e.message : String(e) });
  let unsub: unknown = null, older: unknown = null;
  try { unsub = await syncUnsubscribes({ deadline: started + 45000 }); } catch (e) { unsub = said(e); }
  // the free-days note next, before the welcome batch: it has one day to go
  // out, and a big batch must not use up its time. `now` is when the run
  // started, so a note queued a few seconds after 16:00 waits for
  // tomorrow's run, never for the one after.
  const rc = await runRc(undefined, undefined, started, { deadline: started + 100000 });
  // Black Friday (BFMAIL1, Thursday to Sunday): that day's email to every
  // speech therapist on the list, before the welcome batch, which can wait a day
  let bf: unknown = null;
  // One-time override: the Nov 29 SLP reminder is handled in Resend.
  // Mountain midnight to midnight; keep all other cron work unchanged.
  const useSundayBroadcast = started >= Date.parse("2026-11-29T07:00:00Z") &&
    started < Date.parse("2026-11-30T07:00:00Z");
  if (useSundayBroadcast) {
    bf = { stopped: "nov29-resend-broadcast" };
  } else {
    try { bf = await runBfDaily(everyone, undefined, undefined, started, { deadline: started + 140000 }); } catch (e) { bf = said(e); }
  }
  // stop sending well before maxDuration, so no address is left claimed and unsent
  const r = await runDue(undefined, undefined, undefined, { deadline: started + 150000 });
  const report = await runReports(undefined, undefined, undefined, { force: okManual && req.nextUrl.searchParams.get("report") === "1", deadline: started + 200000 });
  // after the reports, so an address that has one this week is never sent the example
  let weekly: unknown = null;
  try { weekly = await runWeekly(undefined, undefined, undefined, { force: okManual && req.nextUrl.searchParams.get("weekly") === "1", deadline: started + 255000 }); } catch (e) { weekly = said(e); }
  try { older = await backfill({ deadline: started + 265000 }); } catch (e) { older = said(e); }
  // Refer 3 SLPs: put the free coupon on, or take it off, for every clinician
  // whose link has brought someone in. After the mail, with the time left.
  let referrals: unknown = null;
  try { referrals = await syncAllReferralRewards({ deadline: started + 280000 }); } catch (e) { referrals = said(e); }
  return NextResponse.json({ ok: true, ...r, rc, bf, report, weekly, list: { unsub, older }, referrals, trends: await trends });
}
