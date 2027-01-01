import Anthropic from "@anthropic-ai/sdk";
import { NextRequest, NextResponse } from "next/server";
import { foreignOrigin } from "@/lib/origin";
import { PLAN_PROMPT, readNote, readPlan } from "@/lib/practicePlan";
import { rateLimit, spendBudget } from "@/lib/rateLimit";

// The iPhone app's practice plan (lib/practicePlan). No sign-in: a family's
// phone may have none, and the answer is only words from Sona's own list. An
// address may ask 20 times an hour, and everyone together PLAN_DAILY_NOTES a
// day (500, about $10). Any answer but a plan sends the app to its own reader,
// so no refusal here is ever a dead end for a parent.

export const runtime = "nodejs";
export const maxDuration = 15;

const MAX_BODY = 4096;
const headers = { "Cache-Control": "private, no-store" };
const fail = (status: number, error: string) => NextResponse.json({ ok: false, error }, { status, headers });

export async function POST(req: NextRequest) {
  if (foreignOrigin(req)) return fail(403, "Open the practice plan in Sona.");
  const limited = await rateLimit(req, { key: "family-plan", limit: 20, windowSec: 3600, v6prefix: true });
  if (limited) return limited;

  const text = await req.text().catch(() => "");
  if (Buffer.byteLength(text) > MAX_BODY) return fail(413, "That note is too long.");
  let body: unknown = null;
  try { body = JSON.parse(text); } catch { /* no note, below */ }
  const note = readNote(body);
  if (!note) return fail(400, "Type what your child is working on.");

  const apiKey = process.env.ANTHROPIC_API_KEY;
  if (!apiKey) return fail(503, "The plan reader is unavailable.");
  const wanted = Number(process.env.PLAN_DAILY_NOTES);
  const cap = Number.isInteger(wanted) && wanted > 0 ? wanted : 500;
  if (!(await spendBudget("plan:notes:" + new Date().toISOString().slice(0, 10), 1, cap, 2 * 86400))) {
    return fail(503, "The plan reader is resting.");
  }

  try {
    const client = new Anthropic({ apiKey, maxRetries: 0, timeout: 10000 });
    const result = await client.messages.create({
      model: "claude-opus-5-5",
      max_tokens: 1500,
      output_config: { effort: "low" },
      // The word list is the same for everyone, so it is read from the cache.
      system: [{ type: "text", text: PLAN_PROMPT, cache_control: { type: "ephemeral" } }],
      messages: [{ role: "user", content: note }],
    });
    if (result.stop_reason === "refusal" || result.stop_reason === "max_tokens") return fail(502, "Couldn't read that note.");
    const content = result.content.find((part): part is Anthropic.TextBlock => part.type === "text");
    const plan = readPlan(content?.text || "");
    if (plan === "empty") return fail(422, "Which sound is it?");
    if (!plan) return fail(502, "Couldn't read that note.");
    return NextResponse.json({ ok: true, ...plan }, { headers });
  } catch {
    return fail(502, "Couldn't read that note.");
  }
}
