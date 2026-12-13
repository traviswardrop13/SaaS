// Private operator CLI. Read only existing daily totals. No model, roster,
// per-request marker, account, login, prompt or child data is needed.
import { pathToFileURL } from "node:url";

const fields = ["builds", "completed", "calls", "uncertain", "inputTokens", "outputTokens",
  "estimatedMicros", "allocatedMicros"];
const usage = "Usage: node scripts/studio-costs.mjs [--demo] [--html] [--monthly <approved-builds>]";
const million = 1_000_000n;
class ReportError extends Error {}

function options(args) {
  let demo = false, html = false, monthly;
  for (let i=0; i<args.length; i++) {
    if (args[i] === "--demo" && !demo) demo = true;
    else if (args[i] === "--html" && !html) html = true;
    else if (args[i] === "--monthly" && !monthly && /^(?:[1-9]\d{0,8}|1000000000)$/.test(args[i+1])) {
      monthly = BigInt(args[++i]);
    } else throw new ReportError(usage);
  }
  return {demo,html,monthly};
}

function budget(value, maximum) {
  if (typeof value === "string" && /^(?:0|[1-9]\d{0,5})(?:\.\d{1,6})?$/.test(value)) {
    const [whole,fraction=""] = value.split(".");
    const micros = BigInt(whole + fraction.padEnd(6,"0"));
    if (micros > 0n && micros <= maximum * million) return micros;
  }
  throw new ReportError("Check the Originals daily and per-build USD settings.");
}

function config(env) {
  // Use one matching URL/token pair. Prefer read-only credentials.
  const prefix = env.KV_REST_API_URL ? "KV_REST_API" : "UPSTASH_REDIS_REST";
  const base = env[prefix + "_URL"];
  const token = env[prefix + "_READ_ONLY_TOKEN"] ?? env[prefix + "_TOKEN"];
  if (typeof base !== "string" || !/^https:\/\/[a-zA-Z0-9.-]+\/?$/.test(base) ||
      typeof token !== "string" || !/^[\x21-\x7e]{1,4096}$/.test(token)) {
    throw new ReportError("Configure the KV HTTPS endpoint and its read-only token.");
  }
  const daily = budget(env.SONA_STUDIO_ORIGINAL_DAILY_USD,100000n);
  const hold = budget(env.SONA_STUDIO_ORIGINAL_MAX_USD,100n);
  if (hold > daily) throw new ReportError("The daily allowance must cover a full build.");
  return {url:base.replace(/\/$/,"") + "/pipeline", token, daily, hold};
}

async function readDays(days, {url,token}, send) {
  let data;
  try {
    const res = await send(url,{
      method:"POST", redirect:"error", signal:AbortSignal.timeout(12000),
      headers:{Authorization:"Bearer " + token, "Content-Type":"application/json"},
      body:JSON.stringify(days.map(day=>["HMGET","studio:original:" + day,...fields]))
    });
    if (!res.ok) throw Error();
    const body = await res.text();
    if (body.length > 16384) throw Error();
    data = JSON.parse(body);
  } catch {
    // Provider errors can contain credentials, echoed values or endpoint details.
    throw new ReportError("Could not read the Originals ledger. Check KV access and try again.");
  }
  if (!Array.isArray(data) || data.length !== days.length) throw new ReportError("Incomplete ledger response.");
  return data;
}

function readRow(entry,day) {
  const invalid = () => { throw new ReportError("Unknown or inconsistent ledger counters for " + day + "."); };
  const values = entry?.result;
  if (!Array.isArray(values) || Object.keys(entry).length !== 1 || values.length !== fields.length) invalid();
  if (values.every(v=>v === null)) return null;
  // The atomic first hold creates only builds and allocatedMicros. All six
  // remaining counters appear together on the first settlement, even if zero.
  const firstHold = values.slice(1,-1).every(v=>v === null);
  const counts = values.map((v,i)=>{
    if (firstHold && v === null && i > 0 && i < values.length-1) return 0n;
    if (typeof v === "number" && Number.isSafeInteger(v) && v >= 0) return BigInt(v);
    if (typeof v === "string" && /^(?:0|[1-9]\d{0,18})$/.test(v) && BigInt(v) <= 9223372036854775807n) return BigInt(v);
    invalid();
  });
  const [started,done,calls,unknown,input,output,known,allocated] = counts;
  // The first uncertain call ends a build. Every other recorded call
  // contributed positive input usage. Only pending or uncertain work can
  // leave reserved funds, with no more than three calls per settled build.
  const metered = calls - unknown;
  if (!started || (firstHold && !allocated) || allocated < known ||
      done + unknown > started || calls > started*3n || metered < done*2n ||
      input < metered || input > metered*million || output > metered*million ||
      Boolean(input) !== Boolean(known) ||
      (allocated > known && !unknown && (done === started || calls > (started-1n)*3n))) invalid();
  return counts;
}

// A self-contained example. Keep this independent of clocks, secrets and KV.
function synthetic() {
  return [
    [10,9,20,0,45000,21000,450000,450000],
    [8,7,18,0,40000,16000,360000,360000],
    [6,6,12,0,30000,12000,270000,270000],
    [11,10,24,0,55000,22000,495000,495000],
    [9,7,18,1,45000,18000,405000,905000],
    [12,12,26,0,60000,24000,540000,540000],
    [9,7,17,0,40000,17333,380000,880000]
  ].map(result=>({result}));
}

const usd = n => "$" + n/million + "." + String(n%million).padStart(6,"0");
const rowText = values => values.map((v,i)=>String(v).padStart([10,7,9,7,10,14,14][i])).join(" ");
function summary(label,row) {
  if (!row) return label + "  No ledger";
  const [started,done,calls,unknown,,,known,allocated] = row;
  return rowText([label,started,done,calls,unknown,usd(known),usd(allocated-known)]);
}

export async function studioCosts(args,deps={}) {
  if (args.length === 1 && args[0] === "--help") return usage;
  const {demo,html,monthly} = options(args);
  const cfg = demo ? {daily:5000000n,hold:500000n} : config(deps.env ?? process.env);
  const end = demo ? Date.UTC(2026,0,7) : (deps.now ?? new Date()).getTime();
  const days = Array.from({length:7},(_,i)=>new Date(end-(6-i)*86400000).toISOString().slice(0,10));
  const results = demo ? synthetic() : await readDays(days,cfg,deps.fetch ?? globalThis.fetch);
  const rows = days.map((day,i)=>readRow(results[i],day));
  const total = fields.map((_,i)=>rows.reduce((n,row)=>n+(row?.[i] ?? 0n),0n));
  const [,done,,,input,output,known] = total;
  const remaining = cfg.daily - (rows.at(-1)?.[7] ?? 0n);
  const free = remaining > 0n ? remaining : 0n;
  // Apply the scenario before rounding to a microdollar. Failed/rejected
  // builds stay in the numerator. Only accepted manuscripts count below.
  const estimate = n => done ? usd((known*n + done/2n)/done) : "unavailable (no approved builds)";
  if (html) {
    const {costPage} = await import("./studio-cost-page.mjs");
    // Pass only known aggregate values and allowance numbers to the renderer.
    return costPage({demo,monthly,days,rows,total,remaining,free,daily:cfg.daily,hold:cfg.hold,estimate,usd});
  }
  const lines = [
    demo ? "SYNTHETIC EXAMPLE  •  No live data" : "Sona Originals  •  Estimated model costs in USD",
    "",
    rowText(["UTC date","Builds","Approved","Calls","Uncertain","Known USD","Held USD"]),
    ...days.map((day,i)=>summary(day,rows[i])),
    summary("7 days",total),
    "",
    "Metered tokens  " + input + " input and " + output + " output",
    "Known cost per approved build, including failures  " + estimate(1n),
    "Daily headroom on " + days.at(-1) + "  " + usd(free) + " of " + usd(cfg.daily) +
      " (" + free/cfg.hold + " full holds at " + usd(cfg.hold) + ")",
  ];
  if (remaining < 0n) lines.push("Allocation over current daily limit by " + usd(-remaining) + ".");
  if (monthly) lines.push("Monthly scenario for " + monthly + " approved builds  " + estimate(monthly));
  lines.push("", "Held USD combines outstanding and uncertain reservations. Estimates exclude these funds.",
    "Uncertain counts settled builds with incomplete usage. Calls reflect recorded settlements.");
  return lines.join("\n");
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try { console.log(await studioCosts(process.argv.slice(2))); }
  catch (error) {
    console.error(error instanceof ReportError ? error.message : "Unable to prepare the Originals report.");
    process.exitCode = 1;
  }
}
