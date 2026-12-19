import { kvCmd } from "@/lib/slpAuth";

// This shared daily card knows nothing about the person reading it. No caller
// supplies a prompt, a profile, a submitted link, or any other context.
const PROMPT = "Find 3 trends from the last 48 hours in parenting, kids' speech, or education content on TikTok, Instagram and X. For each: what it is, why it's working, and one specific way a speech therapist could use it to make a short video that mentions a kids' speech practice app. No medical claims. Plain words, under 40 words each.";
const LATEST = "creator:trends:latest";
type Item = { what: string; why: string; idea: string };
type Card = { date: string; items: Item[] };

const line = { type: "string", minLength: 1, maxLength: 220 };
const schema = {
  type: "object", additionalProperties: false, required: ["items"],
  properties: {
    items: {
      type: "array", minItems: 3, maxItems: 3,
      items: {
        type: "object", additionalProperties: false, required: ["what", "why", "idea"],
        properties: { what: line, why: line, idea: line },
      },
    },
  },
};

function cleanLine(value: unknown): string {
  if (typeof value !== "string" || value.length > 220 || /[<>]|https?:\/\//i.test(value)) return "";
  return value.replace(/\s+/g, " ").trim();
}

// Rebuild the object from plain text only. Discard a bad batch as a whole,
// so an incomplete response can never push yesterday's useful card out.
function parseItems(value: unknown): Item[] | null {
  if (!Array.isArray(value) || value.length !== 3) return null;
  const items = value.map(row => ({
    what: cleanLine(row?.what), why: cleanLine(row?.why), idea: cleanLine(row?.idea),
  }));
  if (new Set(items.map(i => i.what.toLowerCase())).size !== 3) return null;
  for (const { what, why, idea } of items) {
    const words = [what, why, idea].join(" ");
    if (!what || !why || !idea || words.split(" ").length >= 40) return null;
    if (/\b(diagnos\w*|cur(?:e[sd]?|ing)|treat(?:s|ed|ing|ment)?|guarantee\w*|fix(?:es|ed|ing)?|replac(?:es?|ing) (?:speech )?therapy|certif\w*|c(?:[. -]?c){2})\b/i.test(words)) return null;
  }
  return items;
}

export async function latestCreatorTrends(): Promise<Card | null> {
  try {
    const raw = await kvCmd(["GET", LATEST]);
    if (typeof raw !== "string") return null;
    const { date, items } = JSON.parse(raw);
    const rows = parseItems(items);
    if (rows && typeof date === "string" && /^\d{4}-\d\d-\d\d$/.test(date)) return { date, items: rows };
  } catch { /* A first visit without a card still has the five starter prompts. */ }
  return null;
}

async function research(key: string): Promise<Item[] | null> {
  const signal = AbortSignal.timeout(75_000);
  const ask = (model: string) => fetch("https://api.x.ai/v1/responses", {
    method: "POST", signal, redirect: "error", cache: "no-store",
    headers: { Authorization: "Bearer " + key, "Content-Type": "application/json" },
    body: JSON.stringify({
      model, input: PROMPT, store: false, max_turns: 5,
      tools: [{ type: "web_search" }, { type: "x_search" }], tool_choice: "required",
      text: { format: { type: "json_schema", name: "trends", strict: true, schema } },
    }),
  });
  let response = await ask("grok");
  // Some accounts only recognize a versioned model ID. Never retry a
  // timeout or a busy service, which could double the research bill.
  if ([400, 404, 422].includes(response.status) &&
      /model.{0,60}(?:not.found|does not exist|unknown|invalid)|(?:unknown|invalid).model/i.test(await response.text())) {
    response = await ask("grok-4.7");
  }
  if (!response.ok) return null;
  const result = await response.json();
  if (result.status !== "completed" || !Array.isArray(result.output)) return null;
  const usage = result.usage?.server_side_tool_usage_details;
  const searched = result.output.some((part: { type?: string; status?: string }) =>
    (part.type === "web_search_call" || part.type === "x_search_call") && part.status === "completed");
  if (!searched && !(usage?.web_search_calls > 0 || usage?.x_search_calls > 0)) return null;
  for (const part of result.output) {
    if (part.type !== "message" || !Array.isArray(part.content)) continue;
    for (const block of part.content) {
      if (block.type === "output_text") return parseItems(JSON.parse(block.text).items);
    }
  }
  return null;
}

export async function runCreatorTrends(now = Date.now()) {
  const key = process.env.XAI_API_KEY?.trim();
  if (!key) return "off";
  const date = new Date(now).toISOString().slice(0, 10);
  try {
    // The lock outlives the network deadline. It expires on its own so
    // manual re-runs can recover from an outage without a second paid call
    // after a success. Never expire the last good card itself.
    if (await kvCmd(["SET", "creator:trends:lock", date, "NX", "EX", 120]) !== "OK") return "skipped";
    const previous = await latestCreatorTrends();
    if (previous && previous.date >= date) return "current";
    const items = await research(key);
    if (items && await kvCmd(["SET", LATEST, JSON.stringify({ date, items })]) === "OK") return "saved";
  } catch { /* A vendor or storage failure must never break the mail job. */ }
  return "unchanged";
}
