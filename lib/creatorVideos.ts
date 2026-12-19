import { hashToken, kvCmd } from "@/lib/slpAuth";
import { foreignOrigin } from "@/lib/origin";

// A public video's own view count is the only input. No referral, sale,
// caseload, or child record is involved. Amounts are whole US cents.
export const creatorPay = {
  rateCents: 200, viewsPerUnit: 1000, capCents: 15000, days: 30,
  bonuses: [{ views: 50000, cents: 5000 }, { views: 250000, cents: 15000 }],
  taxCents: 60000,
} as const;

export function videoCents(views: number): number {
  const p = creatorPay;
  const base = Math.min(p.capCents, Math.floor(views / p.viewsPerUnit) * p.rateCents);
  return p.bonuses.reduce((sum, b) => sum + (views >= b.views ? b.cents : 0), base);
}

type Video = {
  id: string; email: string; version: number; url: string; platform: string;
  posted: string; views: number; screenshot: boolean; cents: number;
  status: "submitted" | "approved" | "rejected" | "paid";
  submittedAt: string; approvedAt?: string; paidAt?: string;
};

const calendar = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Boise", dateStyle: "short" });
const day = (now: Date | string) => calendar.format(new Date(now));
const ledger = "{creator-videos}:all";
export const byCreator = (email: string) => "{creator-videos}:by:" + email;
const proofKey = (id: string) => "{creator-videos}:proof:" + id;
const stale = "This video changed. Refresh and check it again.";
const unavailable = "We couldn't check your videos. Please try again.";

class VideoError extends Error {
  constructor(message: string, readonly status = 400) { super(message); }
}

export function videoReply(body: object, status = 200) {
  return Response.json(body, { status, headers: { "Cache-Control": "private, no-store" } });
}

export function videoFailure(error: unknown) {
  const issue = error instanceof VideoError ? error : new VideoError(unavailable, 503);
  return videoReply({ ok: false, error: issue.message }, issue.status);
}

type Input = Record<string, unknown>;
const MAX_PROOF = 500 * 1024;

// The browser sends only the canvas JPEG and a few fields as JSON. Count
// the bytes read as well as checking Content-Length (absent for some posts).
export async function videoInput(req: Request, withProof = false): Promise<Input> {
  if (foreignOrigin(req) || !req.headers.get("origin")) throw new VideoError("Open this page on Sona.", 403);
  if (!/^application\/json(?:;|$)/i.test(req.headers.get("content-type") || "")) throw new VideoError("Send JSON.", 415);
  const max = (withProof ? MAX_PROOF : 0) + 4096;
  const tooBig = new VideoError("That upload is too large. Crop the screenshot to the view count.", 413);
  if (Number(req.headers.get("content-length")) > max) throw tooBig;
  const reader = req.body?.getReader();
  if (!reader) throw new VideoError("Missing video details.");
  const chunks: Uint8Array[] = [];
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.byteLength;
    if (size > max) { await reader.cancel(); throw tooBig; }
    chunks.push(value);
  }
  let data;
  try { data = JSON.parse(Buffer.concat(chunks).toString("utf8")); }
  catch { throw new VideoError("Check your video details."); }
  if (!data || typeof data !== "object" || Array.isArray(data)) throw new VideoError("Check your video details.");
  return data;
}

// Store only a bounded, single-scan JPEG from the screenshot canvas. Strip
// APP and comment segments (including EXIF), reject other media, oversized
// dimensions and data after the end marker. Never accept a file URL.
function screenshot(value: unknown): string {
  if (value === undefined || value === null || value === "") return "";
  const bad = new VideoError("Try a smaller screenshot or send without one.");
  const prefix = "data:image/jpeg;base64,";
  if (typeof value !== "string" || value.length > MAX_PROOF || !value.startsWith(prefix)) throw bad;
  const image = Buffer.from(value.slice(prefix.length), "base64");
  if (prefix + image.toString("base64") !== value || image.length < 32 ||
      image.readUInt16BE(0) !== 0xffd8 || image.readUInt16BE(image.length - 2) !== 0xffd9) throw bad;
  const kept = [image.subarray(0, 2)];
  let frame = false;
  for (let i = 2; i + 4 < image.length;) {
    if (image[i] !== 0xff) throw bad;
    const marker = image[i + 1], length = image.readUInt16BE(i + 2), end = i + 2 + length;
    if (length < 2 || end > image.length - 2) throw bad;
    if (marker === 0xc0) {
      if (frame || length < 11) throw bad;
      const h = image.readUInt16BE(i + 5), w = image.readUInt16BE(i + 7);
      if (!w || !h || w > 1600 || h > 1600) throw bad;
      frame = true;
    } else if (marker === 0xda) {
      if (!frame || length < 8 || end >= image.length - 2) throw bad;
      // Entropy-coded data can contain only stuffed FFs or restart markers.
      for (let j = end; j < image.length - 2; j++) {
        if (image[j] === 0xff && image[++j] !== 0 && (image[j] < 0xd0 || image[j] > 0xd7)) throw bad;
      }
      return prefix + Buffer.concat([...kept, image.subarray(i)]).toString("base64");
    } else if ((marker >= 0xe0 && marker <= 0xef) || marker === 0xfe) {
      i = end;
      continue;
    } else if (![0xc4, 0xdb, 0xdd].includes(marker)) throw bad;
    kept.push(image.subarray(i, end));
    i = end;
  }
  throw bad;
}

// Do not fetch arbitrary links. Store the canonical link without tracking
// fields and key it by platform + post ID, even if the handle later changes.
function postLink(platform: unknown, link: unknown) {
  const bad = new VideoError("Open the video in a browser and paste its full link. Check the platform too.");
  if (typeof link !== "string" || link.length > 2048 || typeof platform !== "string") throw bad;
  let u: URL;
  try { u = new URL(link); } catch { throw bad; }
  if (u.protocol !== "https:" || u.username || u.password || u.port) throw bad;
  const host = u.hostname.replace(/^(www|m|mobile)\./, "");
  const path = u.pathname.replace(/\/$/, "");
  let token = "", url = "";
  if (platform === "tiktok" && host === "tiktok.com") {
    token = /^\/@[\w.]{1,64}\/video\/([1-9]\d{0,24})$/.exec(path)?.[1] || "";
    url = "https://www.tiktok.com" + path;
  } else if (platform === "instagram" && host === "instagram.com") {
    const match = /^\/(?:[\w.]{1,64}\/)?(reels?|p)\/([\w-]{1,64})$/.exec(path);
    token = match?.[2] || "";
    url = "https://www.instagram.com/" + (match?.[1] === "p" ? "p/" : "reel/") + token + "/";
  } else if (platform === "x" && ["x.com", "twitter.com"].includes(host)) {
    token = /^\/(?:\w{1,64}|i\/web)\/status\/([1-9]\d{0,24})(?:\/video\/\d+)?$/.exec(path)?.[1] || "";
    url = "https://x.com/i/status/" + token;
  } else if (platform === "youtube" && ["youtube.com", "youtu.be"].includes(host)) {
    const candidate = host === "youtu.be" ? path.slice(1) :
      path === "/watch" ? u.searchParams.get("v") : /^\/shorts\/([\w-]+)$/.exec(path)?.[1];
    if (candidate && /^[\w-]{11}$/.test(candidate)) token = candidate;
    url = "https://www.youtube.com/watch?v=" + token;
  }
  if (!token) throw bad;
  return { id: hashToken(platform + ":" + token), platform, url };
}

function viewCount(views: unknown): number {
  if (typeof views !== "number" || !Number.isSafeInteger(views) || views < 0) {
    throw new VideoError("Enter a whole number of views.");
  }
  return views;
}

async function readVideo(id: unknown): Promise<Video | null> {
  if (typeof id !== "string" || !/^[0-9a-f]{64}$/.test(id)) throw new VideoError("Invalid video.");
  const raw = await kvCmd(["HGET", ledger, id]);
  if (raw === null) return null;
  if (typeof raw !== "string") throw new VideoError(unavailable, 503);
  return JSON.parse(raw);
}

// Both views, duplicate protection and the private proof move together.
// Compare the exact record reviewed, so a late view update can't turn a
// founder's click into approval of an unseen amount, or reopen a paid row.
// Deleted accounts lose their index. A later payment must not recreate it.
const SAVE = `-- creator-video:save
local old = redis.call('HGET', KEYS[1], ARGV[1]) or ''
if old ~= ARGV[2] then return 0 end
local exists = redis.call('HEXISTS', KEYS[2], ARGV[1])
if old ~= '' and exists == 0 and ARGV[5] == 'submit' then return 0 end
if ARGV[4] == '' then redis.call('DEL', KEYS[3])
elseif ARGV[4] ~= 'keep' then redis.call('SET', KEYS[3], ARGV[4]) end
redis.call('HSET', KEYS[1], ARGV[1], ARGV[3])
if old == '' or exists == 1 then redis.call('HSET', KEYS[2], ARGV[1], ARGV[3]) end
return 1`;

async function save(previous: Video | null, video: Video, proof: string, operation: "submit" | "review") {
  const result = await kvCmd(["EVAL", SAVE, 3, ledger, byCreator(video.email), proofKey(video.id), video.id,
    previous ? JSON.stringify(previous) : "", JSON.stringify(video), proof, operation]);
  if (result === 0) throw new VideoError(stale, 409);
  if (result !== 1) throw new VideoError(unavailable, 503);
  return video;
}

export async function submitVideo(email: string, body: Input, now = new Date()) {
  const link = postLink(body.platform, body.url), views = viewCount(body.views);
  const posted = body.posted;
  if (typeof posted !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(posted) ||
      !Number.isFinite(Date.parse(posted)) || new Date(posted).toISOString().slice(0, 10) !== posted) {
    throw new VideoError("Enter the date you posted your video.");
  }
  const age = (Date.parse(day(now)) - Date.parse(posted)) / 86400000;
  if (age < 0 || age >= creatorPay.days) throw new VideoError(`Submit views within the first ${creatorPay.days} days, starting on the day you post.`);
  const proof = screenshot(body.screenshot);
  const old = await readVideo(link.id);
  if (old && (old.email !== email || old.status !== "submitted" || old.posted !== posted)) {
    throw new VideoError("This link was already submitted. Check your video list.", 409);
  }
  const keep = old?.screenshot && views === old.views && !proof;
  const video: Video = {
    ...link, email, posted, views, screenshot: Boolean(proof || keep), cents: videoCents(views),
    submittedAt: old?.submittedAt || now.toISOString(), version: (old?.version || 0) + 1, status: "submitted",
  };
  return save(old, video, keep ? "keep" : proof, "submit");
}

async function reviewed(id: unknown, version: unknown) {
  const video = await readVideo(id);
  if (!video) throw new VideoError("Video not found.", 404);
  if (video.version !== version) throw new VideoError(stale, 409);
  return video;
}

export async function reviewVideo(body: Input, now = new Date()) {
  const old = await reviewed(body.id, body.version);
  const video = { ...old, version: old.version + 1 };
  if (body.action === "approve" && old.status === "submitted") {
    // A founder can verify the first-window count later, but cannot use
    // later growth. Approval fixes the amount and its earning date.
    if (body.views !== undefined) video.views = viewCount(body.views);
    if (video.views > old.views && Date.parse(day(now)) - Date.parse(old.posted) >= creatorPay.days * 86400000) {
      throw new VideoError("Only views reported in the first " + creatorPay.days + " days count.");
    }
    video.cents = videoCents(video.views);
    video.status = "approved";
    video.approvedAt = now.toISOString();
  } else if (body.action === "reject" && old.status === "submitted") {
    video.status = "rejected";
    video.cents = 0;
  } else if (body.action === "paid" && old.status === "approved") {
    video.status = "paid";
    video.paidAt = now.toISOString();
  } else {
    throw new VideoError("That action isn't available for this video.", 409);
  }
  // Only the count and the review decision are needed after review.
  // Discard the private screenshot in the same write as that decision.
  video.screenshot = false;
  return save(old, video, "", "review");
}

export async function videoProof(id: string, version: number) {
  if (!/^[0-9a-f]{64}$/.test(id)) throw new VideoError("Invalid video.");
  const image = await kvCmd(["GET", proofKey(id)]);
  const row = await reviewed(id, version);
  if (!row.screenshot) throw new VideoError("No screenshot for this video.", 404);
  if (typeof image !== "string") throw new VideoError(unavailable, 503);
  return image;
}

async function videosFor(key: string): Promise<Video[]> {
  const raw = await kvCmd(["HVALS", key]);
  if (!Array.isArray(raw)) throw new VideoError(unavailable, 503);
  const rows: Video[] = raw.map(v => JSON.parse(v));
  return rows.sort((a, b) => b.submittedAt.localeCompare(a.submittedAt));
}

export async function videoEarnings(email: string, now = new Date()) {
  const month = day(now).slice(0, 7);
  const videos = (await videosFor(byCreator(email))).filter(row => row.email === email);
  let monthCents = 0, totalCents = 0;
  for (const row of videos) {
    if (!row.approvedAt || (row.status !== "approved" && row.status !== "paid")) continue;
    totalCents += row.cents;
    if (day(row.approvedAt).startsWith(month)) monthCents += row.cents;
  }
  return { videos, monthCents, totalCents };
}

export async function founderVideos(now = new Date()) {
  const year = day(now).slice(0, 4), videos = await videosFor(ledger);
  const paid = new Map<string, number>();
  for (const row of videos) {
    if (row.status === "paid" && row.paidAt && day(row.paidAt).startsWith(year)) {
      paid.set(row.email, (paid.get(row.email) || 0) + row.cents);
    }
  }
  const tax = Array.from(paid, ([email, cents]) => ({ email, cents })).filter(row => row.cents >= creatorPay.taxCents);
  return { videos, tax, year };
}
