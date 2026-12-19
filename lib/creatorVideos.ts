import { hashToken, kvCmd } from "@/lib/slpAuth";
import { foreignOrigin } from "@/lib/origin";
import { approvalKey, removedKey } from "@/lib/creatorAccess";
import { creatorPay } from "@/lib/creatorConfig";

type Link = { platform: string; url: string; views: number };
type Terms = { viewsPerUnit: number; rateCents: number; capCents: number };
type Video = {
  id: string; email: string; version: number; links: Link[]; terms: Terms;
  posted: string; closesAt: string; views: number; screenshot: boolean; cents: number; bonus: boolean;
  status: "submitted" | "approved" | "rejected" | "paid";
  submittedAt: string; approvedAt?: string; paidAt?: string; deleted?: boolean;
};

// Pool the counts before rounding. Freeze the terms and the closing time on
// submission so a future rate change cannot reprice posts under review.
function estimate(links: Link[], terms: Terms) {
  const views = links.reduce((sum, link) => sum + link.views, 0);
  if (!Number.isSafeInteger(views)) throw new VideoError("Check the number of views.");
  const cents = Math.min(terms.capCents, Math.floor(views / terms.viewsPerUnit) * terms.rateCents);
  return { views, cents };
}

const calendar = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Boise", dateStyle: "short" });
const day = (now: Date | string) => calendar.format(new Date(now));
const ledger = "{creator-videos}:all";
const firstPosts = "{creator-videos}:first";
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
  if (platform === "TikTok" && host === "tiktok.com") {
    token = /^\/@[\w.]{1,64}\/video\/([1-9]\d{0,24})$/.exec(path)?.[1] || "";
    url = "https://www.tiktok.com" + path;
  } else if (platform === "Instagram" && host === "instagram.com") {
    const match = /^\/(?:[\w.]{1,64}\/)?(reels?|p)\/([\w-]{1,64})$/.exec(path);
    token = match?.[2] || "";
    url = "https://www.instagram.com/" + (match?.[1] === "p" ? "p/" : "reel/") + token + "/";
  } else if (platform === "Facebook" && host === "facebook.com") {
    const candidate = path === "/watch" ? u.searchParams.get("v") :
      /^\/(?:reel|(?:[\w.]+\/)?videos)\/(\d+)$/.exec(path)?.[1];
    if (candidate && /^[1-9]\d{0,24}$/.test(candidate)) token = candidate;
    url = path.startsWith("/reel/") ? "https://www.facebook.com/reel/" + token : "https://www.facebook.com/watch/?v=" + token;
  } else if (platform === "YouTube Shorts" && ["youtube.com", "youtu.be"].includes(host)) {
    const candidate = host === "youtu.be" ? path.slice(1) :
      path === "/watch" ? u.searchParams.get("v") : /^\/shorts\/([\w-]+)$/.exec(path)?.[1];
    if (candidate && /^[\w-]{11}$/.test(candidate)) token = candidate;
    url = "https://www.youtube.com/shorts/" + token;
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

// Reserve every platform post and the first-video slot in the same write.
// A creator cannot earn the bonus twice by submitting from two tabs. Review
// compares the exact saved row, so a stale click cannot approve a new amount
// or restore the creator index after account deletion.
const SAVE = `-- creator-video:save
if ARGV[5] == 'submit' and (redis.call('GET', KEYS[6]) ~= ARGV[8] or redis.call('EXISTS', KEYS[7]) == 1) then
  return -2
end
local old = redis.call('HGET', KEYS[1], ARGV[1]) or ''
if old ~= ARGV[2] then return 0 end
local exists = redis.call('HEXISTS', KEYS[2], ARGV[1])
if old ~= '' and exists == 0 and ARGV[5] == 'submit' then return 0 end
for i = 9, #ARGV do
  local claim = redis.call('HGET', KEYS[4], ARGV[i])
  if claim and (old == '' or claim ~= ARGV[1]) then return -1 end
end
local row = ARGV[3]
if old == '' and redis.call('HSETNX', KEYS[5], ARGV[6], ARGV[1]) == 1 and ARGV[7] ~= '' then
  row = ARGV[7]
end
for i = 9, #ARGV do redis.call('HSET', KEYS[4], ARGV[i], ARGV[1]) end
if ARGV[4] == '' then redis.call('DEL', KEYS[3])
elseif ARGV[4] ~= 'keep' then redis.call('SET', KEYS[3], ARGV[4]) end
redis.call('HSET', KEYS[1], ARGV[1], row)
if old == '' or exists == 1 then redis.call('HSET', KEYS[2], ARGV[1], row) end
return row`;

async function save(previous: Video | null, video: Video, proof: string, approvedAt?: string) {
  const eligible = !previous && approvedAt && Date.parse(video.posted) - Date.parse(approvedAt) <= creatorPay.bonusHours * 3600000;
  const bonus = eligible ? { ...video, bonus: true, cents: Math.min(creatorPay.bonusCents, video.terms.capCents) } : null;
  const result = await kvCmd(["EVAL", SAVE, 7, ledger, byCreator(video.email), proofKey(video.id),
    "{creator-videos}:links", firstPosts, approvalKey(video.email), removedKey(video.email),
    video.id, previous ? JSON.stringify(previous) : "",
    JSON.stringify(video), proof, approvedAt ? "submit" : "review", hashToken(video.email),
    bonus ? JSON.stringify(bonus) : "", approvedAt || "",
    ...video.links.map(link => postLink(link.platform, link.url).id)]);
  if (result === -2) throw new VideoError("Creator approval required.", 403);
  if (result === -1 || (result === 0 && !previous)) {
    throw new VideoError("This link was already submitted. Check your video list.", 409);
  }
  if (result === 0) throw new VideoError(stale, 409);
  if (typeof result !== "string") throw new VideoError(unavailable, 503);
  return JSON.parse(result) as Video;
}

async function reviewed(id: unknown, version: unknown) {
  const video = await readVideo(id);
  if (!video) throw new VideoError("Video not found.", 404);
  if (video.version !== version) throw new VideoError(stale, 409);
  return video;
}

function parseLinks(input: unknown): Link[] {
  if (!Array.isArray(input) || !input.length || input.length > creatorPay.maxLinks) {
    throw new VideoError(`Add between 1 and ${creatorPay.maxLinks} video links.`);
  }
  const seen = new Set<string>();
  return input.map(item => {
    const { platform, url } = postLink(item?.platform, item?.url);
    if (seen.has(platform)) throw new VideoError("Add just one link for each platform.");
    seen.add(platform);
    return { platform, url, views: viewCount(item.views) };
  });
}

export async function submitVideo(email: string, approvedAt: string, body: Input, now = new Date()) {
  const links = parseLinks(body.links), posted = body.posted, joined = Date.parse(approvedAt);
  if (typeof posted !== "string" || !Number.isFinite(Date.parse(posted)) ||
      new Date(posted).toISOString() !== posted || !Number.isFinite(joined) ||
      Date.parse(posted) < joined || Date.parse(posted) > now.getTime()) {
    throw new VideoError("Choose the time you posted, between joining and now.");
  }
  const old = body.id === undefined ? null : await reviewed(body.id, body.version);
  if (old && (old.email !== email || old.status !== "submitted" || old.posted !== posted ||
      old.links.some(prior => !links.some(link => link.url === prior.url)))) {
    throw new VideoError("Keep the original links and date. Only submitted videos can be changed.", 409);
  }
  const closesAt = old?.closesAt || new Date(Date.parse(posted) + creatorPay.days * 86400000).toISOString();
  if (Date.parse(closesAt) <= now.getTime()) throw new VideoError("The view window has closed for this video.");
  const proof = screenshot(body.screenshot);
  const keep = old?.screenshot && JSON.stringify(old.links) === JSON.stringify(links) && !proof;
  const { viewsPerUnit, rateCents, capCents } = creatorPay;
  const terms = old?.terms || { viewsPerUnit, rateCents, capCents };
  const { views, cents } = estimate(links, terms);
  const video: Video = {
    id: old?.id || postLink(links[0].platform, links[0].url).id, links, email, posted, closesAt, terms, views,
    screenshot: Boolean(proof || keep), bonus: old?.bonus || false, cents: old?.bonus ? old.cents : cents,
    submittedAt: old?.submittedAt || now.toISOString(), version: (old?.version || 0) + 1, status: "submitted",
  };
  return save(old, video, keep ? "keep" : proof, approvedAt);
}

export async function reviewVideo(body: Input, now = new Date()) {
  const old = await reviewed(body.id, body.version);
  if (old.deleted && body.action !== "paid") throw new VideoError("This account was deleted.", 409);
  const video = { ...old, version: old.version + 1 };
  const pending = old.status === "submitted";
  if ((body.action === "approve" && pending) ||
      (body.action === "update" && (pending || old.status === "approved"))) {
    const closed = now.getTime() >= Date.parse(old.closesAt);
    const counts = body.views;
    if (body.action === "update" && closed) throw new VideoError("The view window has closed for this video.");
    if (counts !== undefined || body.action === "update") {
      if (!Array.isArray(counts) || counts.length !== old.links.length) throw new VideoError("Check each view count.");
      video.links = old.links.map((link, i) => {
        const views = viewCount(counts[i]);
        if (closed && views > link.views) throw new VideoError("Only views reported before the window closed count.");
        return { ...link, views };
      });
      const { views, cents } = estimate(video.links, old.terms);
      video.views = views;
      if (!old.bonus) video.cents = cents;
    }
    if (body.action === "approve") {
      video.status = "approved";
      video.approvedAt = now.toISOString();
    }
  } else if (body.action === "reject" && pending) {
    video.status = "rejected";
    video.cents = 0;
  } else if (body.action === "paid" && old.status === "approved") {
    video.status = "paid";
    video.paidAt = now.toISOString();
  } else {
    throw new VideoError("That action isn't available for this video.", 409);
  }
  // Discard the optional screenshot once a decision has been made.
  video.screenshot = old.screenshot && video.status === "submitted";
  return save(old, video, video.screenshot ? "keep" : "");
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

// The marker survives account deletion. An empty video list alone cannot
// tell a returning creator whether a new post would qualify for the bonus.
export async function firstVideoUsed(email: string): Promise<boolean> {
  const id = await kvCmd(["HGET", firstPosts, hashToken(email)]);
  if (id === null) return false;
  if (typeof id !== "string" || !/^[0-9a-f]{64}$/.test(id)) throw new VideoError(unavailable, 503);
  return true;
}

export async function videoEarnings(email: string, now = new Date()) {
  const month = day(now).slice(0, 7);
  const [rows, used] = await Promise.all([videosFor(byCreator(email)), firstVideoUsed(email)]);
  const videos = rows.filter(row => row.email === email);
  let monthCents = 0, allCents = 0, bonusEarned = false;
  for (const row of videos) {
    if (!row.approvedAt || (row.status !== "approved" && row.status !== "paid")) continue;
    allCents += row.cents;
    if (row.bonus) bonusEarned = true;
    if (day(row.approvedAt).startsWith(month)) monthCents += row.cents;
  }
  return { videos, monthCents, allCents, bonusEarned, firstVideoUsed: used || videos.length > 0 };
}

export async function founderVideos(now = new Date()) {
  const year = day(now).slice(0, 4), videos = await videosFor(ledger);
  const paid = new Map<string, number>();
  for (const row of videos) {
    if (row.status === "paid" && row.paidAt && day(row.paidAt).startsWith(year)) {
      paid.set(row.email, (paid.get(row.email) || 0) + row.cents);
    }
  }
  const tax = Array.from(paid, ([email, cents]) => ({ email, cents })).filter(row => row.cents > creatorPay.taxCents);
  return { videos, tax, year };
}

// On account deletion, erase every screenshot, pending or rejected video,
// and the creator index. Keep only the financial record for amounts owed or
// paid. Hashed post IDs and the first-video marker block duplicate claims.
const DELETE = `-- creator-video:delete
local rows = redis.call('HGETALL', KEYS[2])
for i = 1, #rows, 2 do
  local id = rows[i]
  local v = cjson.decode(rows[i + 1])
  redis.call('DEL', KEYS[3] .. id)
  if v.status == 'approved' or v.status == 'paid' then
    local record = cjson.encode({
      id=id, email=v.email, version=v.version+1, cents=v.cents, status=v.status,
      posted=v.posted, submittedAt=v.submittedAt, approvedAt=v.approvedAt, paidAt=v.paidAt,
      views=0, deleted=true, screenshot=false
    })
    -- Redis cjson encodes an empty Lua table as an object. Return an array.
    redis.call('HSET', KEYS[1], id, string.sub(record, 1, -2) .. ',"links":[]}')
  else
    redis.call('HDEL', KEYS[1], id)
  end
end
redis.call('DEL', KEYS[2])
return 1`;

export async function deleteCreatorVideos(email: string, kv = kvCmd): Promise<boolean> {
  return await kv(["EVAL", DELETE, 3, ledger, byCreator(email), proofKey("")]) === 1;
}
