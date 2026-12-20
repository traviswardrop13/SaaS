import Anthropic from "@anthropic-ai/sdk";
import { NextResponse } from "next/server";
import { creatorSession } from "@/lib/creatorAccess";
import { creatorPay } from "@/lib/creatorConfig";
import { CREATOR_SCRIPT_PROMPT, creatorScriptFormat, readCreatorAnswers, readCreatorScript } from "@/lib/creatorScript";
import { RL_SPEND_SCRIPT } from "@/lib/rateLimit";
import { hashToken, kvCmd } from "@/lib/slpAuth";

export const runtime = "nodejs";
export const maxDuration = 30;

const headers = { "Cache-Control": "private, no-store" };
const failed = "We couldn't write that script. Try a different answer.";
const unavailable = "Scripts are unavailable right now. Try again later.";
const day = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Boise", dateStyle: "short" });
const maxBytes = 8192;

function error(message: string, status: number) {
  return NextResponse.json({ ok: false, error: message }, { status, headers });
}

export async function POST(req: Request) {
  if (req.headers.get("origin") !== new URL(req.url).origin) return error("Open the Creator Hub from your dashboard.", 403);
  let session;
  try { session = await creatorSession(req); } catch { return error(unavailable, 503); }
  if (!session) return error("Sign in to write a script.", 401);
  if (!session.approved || session.removed) return error("Join the Creator Hub to write a script.", 403);
  if (req.headers.get("content-type")?.split(";")[0].trim() !== "application/json") return error("Send text answers only.", 415);
  if (Number(req.headers.get("content-length")) > maxBytes) return error("Please shorten your answers.", 413);
  const text = await req.text().catch(() => "");
  if (Buffer.byteLength(text) > maxBytes) return error("Please shorten your answers.", 413);
  let body;
  try { body = JSON.parse(text); } catch { return error("Check your answers and try again.", 400); }
  const input = readCreatorAnswers(body);
  if ("error" in input) return error(input.error, 400);

  const apiKey = process.env.ANTHROPIC_API_KEY;
  if (!apiKey) return error(unavailable, 503);
  // One charge per generation attempt, including concurrent retries. A new
  // Boise date starts a fresh bucket. No local fallback if KV is unavailable.
  const key = "creator:scripts:" + hashToken(session.email) + ":" + day.format(new Date());
  const limit = creatorPay.scriptsPerDay;
  const used = await kvCmd(["EVAL", RL_SPEND_SCRIPT, 1, key, 1, limit, 48 * 3600]);
  if (used === -1) return error("You've used today's scripts. Try again tomorrow.", 429);
  if (typeof used !== "number" || !Number.isInteger(used) || used < 1 || used > limit) return error(unavailable, 503);

  try {
    const client = new Anthropic({
      apiKey, authToken: null, baseURL: "https://api.anthropic.com", logLevel: "off", maxRetries: 0, timeout: 25000,
    });
    const result = await client.messages.create({
      model: "claude-opus-5-5", max_tokens: 1500,
      output_config: { effort: "low", format: creatorScriptFormat },
      system: CREATOR_SCRIPT_PROMPT,
      messages: [{ role: "user", content: JSON.stringify(input.answers) }],
    });
    if (result.stop_reason !== "end_turn") return error(failed, 502);
    const content = result.content.filter(part => part.type === "text");
    const script = content.length === 1 && readCreatorScript(content[0].text);
    if (!script) return error(failed, 502);
    return NextResponse.json({ ok: true, script, remaining: limit - used }, { headers });
  } catch {
    return error(unavailable, 502);
  }
}
