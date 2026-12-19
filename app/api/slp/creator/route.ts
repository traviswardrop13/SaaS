import { creatorSession } from "@/lib/creatorAccess";
import { creatorContent } from "@/lib/creatorContent";
import { latestCreatorTrends } from "@/lib/creatorTrends";
import { creatorPay } from "@/lib/creatorVideos";
import { kvCmd } from "@/lib/slpAuth";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

function reply(body: object, status = 200) {
  return Response.json(body, { status, headers: { "Cache-Control": "private, no-store" } });
}

// Monday through Sunday in the same calendar used for creator earnings.
// Only the weekly checkbox expires. Ticking one never overwrites another tab.
function week() {
  const today = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Boise", dateStyle: "short" }).format(new Date());
  const monday = new Date(today + "T00:00:00Z");
  monday.setUTCDate(monday.getUTCDate() - (monday.getUTCDay() + 6) % 7);
  return monday.toISOString().slice(0, 10);
}

async function hub(req: Request, write: boolean) {
  const unavailable = () => reply({ ok: false, error: "Please try again in a moment." }, 503);
  try {
    const session = await creatorSession(req);
    if (!session) return reply({ ok: false, error: "Please sign in again." }, 401);
    if (!session.approved) return reply({ ok: false, error: "Creator approval required." }, 403);
    const key = "creator:steps:" + session.email;
    const fields = ["setup", "make", "submit", "week"];
    const monday = week();
    if (write) {
      if (!req.headers.get("origin") || !/^application\/json(?:;|$)/i.test(req.headers.get("content-type") || "") ||
          Number(req.headers.get("content-length")) > 512) return reply({ ok: false }, 400);
      const data = await req.json().catch(() => null);
      if (!Number.isInteger(data?.step) || !fields[data.step] || typeof data.checked !== "boolean") {
        return reply({ ok: false }, 400);
      }
      const value = data.checked ? (data.step === 3 ? monday : "1") : "0";
      const result = await kvCmd(["HSET", key, fields[data.step], value]);
      return typeof result === "number" ? reply({ ok: true }) : unavailable();
    }
    const [progress, trends] = await Promise.all([kvCmd(["HMGET", key, ...fields]), latestCreatorTrends()]);
    if (!Array.isArray(progress) || progress.length !== 4) return unavailable();
    return reply({
      ok: true, ...creatorContent, pay: creatorPay, trends,
      checks: progress.map((v, i) => v === (i === 3 ? monday : "1")),
    });
  } catch { return unavailable(); }
}

export function GET(req: Request) { return hub(req, false); }
export function POST(req: Request) { return hub(req, true); }
